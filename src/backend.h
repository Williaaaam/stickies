#pragma once

#include <QAbstractListModel>
#include <QObject>
#include <QRegion>
#include <QTimer>
#include <QVariantList>
#include <QVector>

struct StickyNoteData {
    QString id;
    QString text;
    QString color;
    double x = 80.0;
    double y = 80.0;
    int zIndex = 1;
    double rotation = 0.0;
    qint64 createdAt = 0;
};

struct NoteColorSpec {
    QString name;
    QString body;
    QString header;
    QString fold;
    QString ink;
};

class NoteModel : public QAbstractListModel {
    Q_OBJECT

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        TextRole,
        ColorRole,
        HeaderColorRole,
        FoldColorRole,
        XRole,
        YRole,
        ZIndexRole,
        RotationRole,
    };

    explicit NoteModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    const QVector<StickyNoteData> &items() const { return m_items; }
    int indexOfId(const QString &id) const;

    void setItems(QVector<StickyNoteData> items);
    void appendItem(const StickyNoteData &item);
    bool replaceAt(int row, const StickyNoteData &item);
    bool removeById(const QString &id, StickyNoteData *removed = nullptr);
    bool updatePosition(const QString &id, double x, double y);
    bool updateColor(const QString &id, const QString &color);
    bool updateText(const QString &id, const QString &text);
    bool updateZIndex(const QString &id, int zIndex);

    static NoteColorSpec colorSpecFor(const QString &bodyColor);
    static const QVector<NoteColorSpec> &colorPalette();

private:
    QVector<StickyNoteData> m_items;
};

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QAbstractListModel *notes READ notes CONSTANT)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int noteWidth READ noteWidth CONSTANT)
    Q_PROPERTY(int noteHeight READ noteHeight CONSTANT)
    Q_PROPERTY(QVariantList palette READ palette CONSTANT)
    Q_PROPERTY(bool placing READ placing NOTIFY placingChanged)
    Q_PROPERTY(QString placingColor READ placingColor WRITE setPlacingColor NOTIFY placingColorChanged)
    Q_PROPERTY(bool placingFromExisting READ placingFromExisting NOTIFY placingChanged)
    Q_PROPERTY(QString peelingNoteId READ peelingNoteId NOTIFY placingChanged)
    Q_PROPERTY(QString peelingNoteText READ peelingNoteText NOTIFY placingChanged)
    Q_PROPERTY(double placingOriginX READ placingOriginX NOTIFY placingChanged)
    Q_PROPERTY(double placingOriginY READ placingOriginY NOTIFY placingChanged)
    Q_PROPERTY(QString focusedNoteId READ focusedNoteId NOTIFY focusedNoteIdChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)

public:
    static constexpr int kNoteWidth = 240;
    static constexpr int kNoteHeight = 240;

    explicit Backend(const QString &storagePath = {}, QObject *parent = nullptr);
    ~Backend() override;

    QAbstractListModel *notes() { return &m_model; }
    int count() const { return m_model.rowCount(); }
    int noteWidth() const { return kNoteWidth; }
    int noteHeight() const { return kNoteHeight; }
    QVariantList palette() const;
    bool placing() const { return m_placing; }
    QString placingColor() const { return m_placingColor; }
    bool placingFromExisting() const { return m_placingFromExisting; }
    QString peelingNoteId() const { return m_peelingNoteId; }
    QString peelingNoteText() const { return m_peelingNoteText; }
    double placingOriginX() const { return m_placingOriginX; }
    double placingOriginY() const { return m_placingOriginY; }
    QString focusedNoteId() const { return m_focusedNoteId; }
    bool canUndo() const { return !m_undoStack.isEmpty(); }
    QString storagePath() const { return m_storagePath; }

    void setPlacingColor(const QString &color);

    Q_INVOKABLE void startPlacing(const QString &color = {}, const QString &sourceNoteId = {});
    Q_INVOKABLE void cancelPlacing();
    Q_INVOKABLE QString placeNote(double x, double y, const QString &color = {});
    Q_INVOKABLE void updateText(const QString &id, const QString &text);
    Q_INVOKABLE void moveNote(const QString &id, double x, double y, bool saveNow = false);
    Q_INVOKABLE void setColor(const QString &id, const QString &color);
    Q_INVOKABLE void bringToFront(const QString &id);
    Q_INVOKABLE void deleteNote(const QString &id);
    Q_INVOKABLE void undoDelete();
    Q_INVOKABLE void saveNow();
    Q_INVOKABLE void clearFocusedNote();

    Q_INVOKABLE QString headerColorFor(const QString &bodyColor) const;
    Q_INVOKABLE QString foldColorFor(const QString &bodyColor) const;

    QRegion interactiveRegion(int padding = 10) const;

signals:
    void countChanged();
    void placingChanged();
    void placingColorChanged();
    void focusedNoteIdChanged();
    void undoChanged();
    void regionsChanged();

private:
    void load();
    void scheduleSave();
    int nextZIndex() const;
    double subtleRotationFor(const QString &id) const;

    QString m_storagePath;
    NoteModel m_model;
    QVector<StickyNoteData> m_undoStack;
    QTimer m_saveDebounce;
    bool m_dirty = false;
    bool m_placing = false;
    bool m_placingFromExisting = false;
    QString m_peelingNoteId;
    QString m_peelingNoteText;
    double m_placingOriginX = 0.0;
    double m_placingOriginY = 0.0;
    QString m_placingColor;
    QString m_focusedNoteId;
};
