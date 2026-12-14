#include "backend.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>
#include <QVariantMap>
#include <algorithm>
#include <cmath>

namespace {

QString defaultStoragePath() {
    QString dataDir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    if (dataDir.isEmpty())
        dataDir = QDir::homePath() + "/.local/share";
    return dataDir + "/stickies/notes.json";
}

} // namespace

NoteModel::NoteModel(QObject *parent) : QAbstractListModel(parent) {}

const QVector<NoteColorSpec> &NoteModel::colorPalette() {
    static const QVector<NoteColorSpec> kPalette = {
        {"Yellow",   "#FFF3A1", "#F4DF6D", "#E4CB4D", "#1E1D18"},
        {"Coral",    "#FFD1DC", "#F7B0C2", "#E692A8", "#23191C"},
        {"Mint",     "#CAF3D7", "#9EE4B5", "#81D29C", "#16211A"},
        {"Sky",      "#C8E9FF", "#9AD5FC", "#7BC0F0", "#162028"},
        {"Lavender", "#E4D5FF", "#CBB2FA", "#B394EE", "#1F1A29"},
        {"Peach",    "#FFE1C4", "#FFC794", "#F0AF75", "#261D15"},
    };
    return kPalette;
}

NoteColorSpec NoteModel::colorSpecFor(const QString &bodyColor) {
    const auto &pal = colorPalette();
    for (const auto &spec : pal) {
        if (spec.body.compare(bodyColor, Qt::CaseInsensitive) == 0)
            return spec;
    }
    return pal.first();
}

int NoteModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_items.size();
}

QVariant NoteModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_items.size())
        return {};
    const auto &item = m_items.at(index.row());
    switch (role) {
    case IdRole:          return item.id;
    case TextRole:        return item.text;
    case ColorRole:       return item.color;
    case HeaderColorRole: return colorSpecFor(item.color).header;
    case FoldColorRole:   return colorSpecFor(item.color).fold;
    case XRole:           return item.x;
    case YRole:           return item.y;
    case ZIndexRole:      return item.zIndex;
    case RotationRole:    return item.rotation;
    default:              return {};
    }
}

QHash<int, QByteArray> NoteModel::roleNames() const {
    return {
        {IdRole, "noteId"},
        {TextRole, "noteText"},
        {ColorRole, "noteColor"},
        {HeaderColorRole, "headerColor"},
        {FoldColorRole, "foldColor"},
        {XRole, "noteX"},
        {YRole, "noteY"},
        {ZIndexRole, "noteZ"},
        {RotationRole, "noteRotation"},
    };
}

int NoteModel::indexOfId(const QString &id) const {
    for (int i = 0; i < m_items.size(); ++i) {
        if (m_items.at(i).id == id)
            return i;
    }
    return -1;
}

void NoteModel::setItems(QVector<StickyNoteData> items) {
    beginResetModel();
    m_items = std::move(items);
    endResetModel();
}

void NoteModel::appendItem(const StickyNoteData &item) {
    const int row = m_items.size();
    beginInsertRows(QModelIndex(), row, row);
    m_items.append(item);
    endInsertRows();
}

bool NoteModel::replaceAt(int row, const StickyNoteData &item) {
    if (row < 0 || row >= m_items.size())
        return false;
    beginRemoveRows(QModelIndex(), row, row);
    m_items.removeAt(row);
    endRemoveRows();
    beginInsertRows(QModelIndex(), row, row);
    m_items.insert(row, item);
    endInsertRows();
    return true;
}

bool NoteModel::removeById(const QString &id, StickyNoteData *removed) {
    const int row = indexOfId(id);
    if (row < 0)
        return false;
    if (removed)
        *removed = m_items.at(row);
    beginRemoveRows(QModelIndex(), row, row);
    m_items.removeAt(row);
    endRemoveRows();
    return true;
}

bool NoteModel::updatePosition(const QString &id, double x, double y) {
    const int row = indexOfId(id);
    if (row < 0)
        return false;
    auto &item = m_items[row];
    if (qFuzzyCompare(item.x + 1.0, x + 1.0) && qFuzzyCompare(item.y + 1.0, y + 1.0))
        return false;
    item.x = x;
    item.y = y;
    const QModelIndex idx = index(row);
    emit dataChanged(idx, idx, {XRole, YRole});
    return true;
}

bool NoteModel::updateColor(const QString &id, const QString &color) {
    const int row = indexOfId(id);
    if (row < 0)
        return false;
    const QString canonical = colorSpecFor(color).body;
    if (m_items[row].color == canonical)
        return false;
    m_items[row].color = canonical;
    const QModelIndex idx = index(row);
    emit dataChanged(idx, idx, {ColorRole, HeaderColorRole, FoldColorRole});
    return true;
}

bool NoteModel::updateText(const QString &id, const QString &text) {
    const int row = indexOfId(id);
    if (row < 0)
        return false;
    if (m_items[row].text == text)
        return false;
    // Update backing store without emitting dataChanged on TextRole so the
    // active QML TextEdit never resets its cursor while the user is typing.
    m_items[row].text = text;
    return true;
}

bool NoteModel::updateZIndex(const QString &id, int zIndex) {
    const int row = indexOfId(id);
    if (row < 0)
        return false;
    if (m_items[row].zIndex == zIndex)
        return false;
    m_items[row].zIndex = zIndex;
    const QModelIndex idx = index(row);
    emit dataChanged(idx, idx, {ZIndexRole});
    return true;
}

Backend::Backend(const QString &storagePath, QObject *parent)
    : QObject(parent),
      m_storagePath(storagePath.isEmpty() ? defaultStoragePath() : storagePath),
      m_placingColor(NoteModel::colorPalette().first().body) {
    m_saveDebounce.setSingleShot(true);
    m_saveDebounce.setInterval(300);
    connect(&m_saveDebounce, &QTimer::timeout, this, &Backend::saveNow);
    load();
}

Backend::~Backend() {
    if (m_dirty)
        saveNow();
}

QVariantList Backend::palette() const {
    QVariantList list;
    for (const auto &spec : NoteModel::colorPalette()) {
        QVariantMap map;
        map["name"] = spec.name;
        map["body"] = spec.body;
        map["header"] = spec.header;
        map["fold"] = spec.fold;
        map["ink"] = spec.ink;
        list.append(map);
    }
    return list;
}

void Backend::setPlacingColor(const QString &color) {
    const QString canonical = NoteModel::colorSpecFor(color).body;
    if (m_placingColor == canonical)
        return;
    m_placingColor = canonical;
    emit placingColorChanged();
}

void Backend::startPlacing(const QString &color, const QString &sourceNoteId) {
    // Peel directly from the specified note, or from the first existing note on
    // the desktop when one exists. The peeled sheet carries that note's text,
    // leaving a fresh blank note underneath in its place.
    const StickyNoteData *origin = nullptr;
    if (!sourceNoteId.isEmpty()) {
        const int idx = m_model.indexOfId(sourceNoteId);
        if (idx >= 0)
            origin = &m_model.items().at(idx);
    }
    if (!origin && !m_model.items().isEmpty())
        origin = &m_model.items().first();

    if (origin) {
        m_placingFromExisting = true;
        m_peelingNoteId = origin->id;
        m_peelingNoteText = origin->text;
        m_placingOriginX = origin->x;
        m_placingOriginY = origin->y;
        setPlacingColor(color.isEmpty() ? origin->color : color);
    } else {
        m_placingFromExisting = false;
        m_peelingNoteId.clear();
        m_peelingNoteText.clear();
        m_placingOriginX = 0.0;
        m_placingOriginY = 0.0;
        if (!color.isEmpty())
            setPlacingColor(color);
    }

    m_placing = true;
    emit placingChanged();
}

void Backend::cancelPlacing() {
    if (!m_placing)
        return;
    m_placing = false;
    m_placingFromExisting = false;
    m_peelingNoteId.clear();
    m_peelingNoteText.clear();
    emit placingChanged();
}

QString Backend::placeNote(double x, double y, const QString &color) {
    const QString chosenColor = NoteModel::colorSpecFor(color.isEmpty() ? m_placingColor : color).body;

    StickyNoteData placed;
    placed.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    placed.text = m_placingFromExisting ? m_peelingNoteText : QString();
    placed.color = chosenColor;
    placed.x = std::round(x);
    placed.y = std::round(y);
    placed.zIndex = nextZIndex();
    placed.rotation = subtleRotationFor(placed.id);
    placed.createdAt = QDateTime::currentMSecsSinceEpoch();

    QString nextFocusId = placed.id;

    if (m_placingFromExisting) {
        // Leave a fresh blank note in the exact spot of the note that was peeled
        // off, so the user can write on or move the newly revealed sheet.
        const int sourceRow = m_model.indexOfId(m_peelingNoteId);
        if (sourceRow >= 0) {
            const StickyNoteData orig = m_model.items().at(sourceRow);
            StickyNoteData freshUnderneath;
            freshUnderneath.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
            freshUnderneath.text = QString();
            freshUnderneath.color = orig.color;
            freshUnderneath.x = orig.x;
            freshUnderneath.y = orig.y;
            freshUnderneath.zIndex = orig.zIndex;
            freshUnderneath.rotation = orig.rotation;
            freshUnderneath.createdAt = QDateTime::currentMSecsSinceEpoch();
            m_model.replaceAt(sourceRow, freshUnderneath);
            nextFocusId = freshUnderneath.id;
        }
    }

    m_model.appendItem(placed);
    m_focusedNoteId = nextFocusId;

    m_placing = false;
    m_placingFromExisting = false;
    m_peelingNoteId.clear();
    m_peelingNoteText.clear();

    emit placingChanged();
    emit countChanged();
    emit focusedNoteIdChanged();
    emit regionsChanged();

    m_dirty = true;
    saveNow();
    return placed.id;
}

void Backend::updateText(const QString &id, const QString &text) {
    if (m_model.updateText(id, text))
        scheduleSave();
}

void Backend::moveNote(const QString &id, double x, double y, bool saveImmediately) {
    if (m_model.updatePosition(id, std::round(x), std::round(y))) {
        emit regionsChanged();
        if (saveImmediately) {
            m_dirty = true;
            saveNow();
        } else {
            scheduleSave();
        }
    } else if (saveImmediately && m_dirty) {
        saveNow();
    }
}

void Backend::setColor(const QString &id, const QString &color) {
    if (m_model.updateColor(id, color)) {
        m_dirty = true;
        saveNow();
    }
}

void Backend::bringToFront(const QString &id) {
    const int row = m_model.indexOfId(id);
    if (row < 0)
        return;
    const int currentZ = m_model.items().at(row).zIndex;
    int maxZ = 0;
    for (const auto &item : m_model.items())
        maxZ = std::max(maxZ, item.zIndex);
    if (currentZ >= maxZ && maxZ > 0)
        return;
    if (m_model.updateZIndex(id, maxZ + 1))
        scheduleSave();
}

void Backend::deleteNote(const QString &id) {
    StickyNoteData removed;
    if (!m_model.removeById(id, &removed))
        return;
    m_undoStack.append(removed);
    if (m_undoStack.size() > 20)
        m_undoStack.removeFirst();

    if (m_focusedNoteId == id) {
        m_focusedNoteId.clear();
        emit focusedNoteIdChanged();
    }

    emit countChanged();
    emit undoChanged();
    emit regionsChanged();

    m_dirty = true;
    saveNow();
}

void Backend::undoDelete() {
    if (m_undoStack.isEmpty())
        return;
    StickyNoteData restored = m_undoStack.takeLast();
    restored.zIndex = nextZIndex();
    m_model.appendItem(restored);
    m_focusedNoteId = restored.id;

    emit countChanged();
    emit undoChanged();
    emit focusedNoteIdChanged();
    emit regionsChanged();

    m_dirty = true;
    saveNow();
}

void Backend::clearFocusedNote() {
    if (m_focusedNoteId.isEmpty())
        return;
    m_focusedNoteId.clear();
    emit focusedNoteIdChanged();
}

QString Backend::headerColorFor(const QString &bodyColor) const {
    return NoteModel::colorSpecFor(bodyColor).header;
}

QString Backend::foldColorFor(const QString &bodyColor) const {
    return NoteModel::colorSpecFor(bodyColor).fold;
}

QRegion Backend::interactiveRegion(int padding) const {
    QRegion region;
    for (const auto &note : m_model.items()) {
        const QRect rect(
            static_cast<int>(std::floor(note.x)) - padding,
            static_cast<int>(std::floor(note.y)) - padding,
            kNoteWidth + padding * 2,
            kNoteHeight + padding * 2
        );
        region += rect;
    }
    return region;
}

void Backend::load() {
    QFile file(m_storagePath);
    if (!file.open(QIODevice::ReadOnly))
        return;

    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    if (!doc.isObject())
        return;

    const QJsonArray arr = doc.object().value("notes").toArray();
    QVector<StickyNoteData> loaded;
    loaded.reserve(arr.size());

    int fallbackZ = 1;
    for (const auto &val : arr) {
        if (!val.isObject())
            continue;
        const QJsonObject obj = val.toObject();
        StickyNoteData note;
        note.id = obj.value("id").toString();
        if (note.id.isEmpty())
            note.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
        note.text = obj.value("text").toString();
        note.color = NoteModel::colorSpecFor(obj.value("color").toString()).body;
        note.x = obj.value("x").toDouble(80.0);
        note.y = obj.value("y").toDouble(80.0);
        note.zIndex = obj.value("zIndex").toInt(fallbackZ++);
        note.rotation = obj.contains("rotation") ? obj.value("rotation").toDouble(0.0)
                                                 : subtleRotationFor(note.id);
        note.createdAt = static_cast<qint64>(obj.value("createdAt").toDouble(0.0));
        loaded.append(note);
    }

    m_model.setItems(std::move(loaded));
}

void Backend::scheduleSave() {
    m_dirty = true;
    m_saveDebounce.start();
}

void Backend::saveNow() {
    m_saveDebounce.stop();
    const QFileInfo info(m_storagePath);
    QDir().mkpath(info.absolutePath());

    QJsonArray arr;
    for (const auto &note : m_model.items()) {
        QJsonObject obj;
        obj["id"] = note.id;
        obj["text"] = note.text;
        obj["color"] = note.color;
        obj["x"] = note.x;
        obj["y"] = note.y;
        obj["zIndex"] = note.zIndex;
        obj["rotation"] = note.rotation;
        obj["createdAt"] = static_cast<double>(note.createdAt);
        arr.append(obj);
    }

    QJsonObject root;
    root["version"] = 1;
    root["notes"] = arr;

    // QSaveFile writes beside the target and atomically renames on commit.
    QSaveFile file(m_storagePath);
    if (!file.open(QIODevice::WriteOnly))
        return;
    file.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    if (file.commit())
        m_dirty = false;
}

int Backend::nextZIndex() const {
    int maxZ = 0;
    for (const auto &item : m_model.items())
        maxZ = std::max(maxZ, item.zIndex);
    return maxZ + 1;
}

double Backend::subtleRotationFor(const QString &id) const {
    const uint h = qHash(id);
    // Gentle hand-placed angle between -0.9 and +0.9 degrees.
    return (static_cast<int>(h % 19) - 9) * 0.1;
}
