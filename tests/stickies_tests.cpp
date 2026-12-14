#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QtTest>

#include "backend.h"
#include "theme.h"
#include "translator.h"

class StickiesTests : public QObject {
    Q_OBJECT

private slots:
    void placeMoveRecolorAndPersist()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath("notes.json");

        QString noteId;
        {
            Backend backend(path);
            QCOMPARE(backend.count(), 0);
            backend.startPlacing("#FFD1DC");
            QVERIFY(backend.placing());
            QCOMPARE(backend.placingColor(), QString("#FFD1DC"));

            noteId = backend.placeNote(140.4, 210.7);
            QVERIFY(!noteId.isEmpty());
            QVERIFY(!backend.placing());
            QCOMPARE(backend.count(), 1);
            QCOMPARE(backend.focusedNoteId(), noteId);

            backend.updateText(noteId, "Buy milk\nCall Alex");
            backend.moveNote(noteId, 320.0, 180.0, true);
            backend.setColor(noteId, "#CAF3D7");
            backend.saveNow();
        }

        // Reload in a fresh Backend to verify persistence across restarts.
        Backend reloaded(path);
        QCOMPARE(reloaded.count(), 1);
        const QModelIndex idx = reloaded.notes()->index(0, 0);
        QCOMPARE(reloaded.notes()->data(idx, NoteModel::IdRole).toString(), noteId);
        QCOMPARE(reloaded.notes()->data(idx, NoteModel::TextRole).toString(), QString("Buy milk\nCall Alex"));
        QCOMPARE(reloaded.notes()->data(idx, NoteModel::ColorRole).toString(), QString("#CAF3D7"));
        QCOMPARE(reloaded.notes()->data(idx, NoteModel::XRole).toDouble(), 320.0);
        QCOMPARE(reloaded.notes()->data(idx, NoteModel::YRole).toDouble(), 180.0);
    }

    void deleteAndUndoRestore()
    {
        QTemporaryDir dir;
        Backend backend(dir.filePath("notes.json"));

        const QString id = backend.placeNote(50, 60, "#FFF3A1");
        backend.updateText(id, "Keep me");
        QCOMPARE(backend.count(), 1);
        QVERIFY(!backend.canUndo());

        backend.deleteNote(id);
        QCOMPARE(backend.count(), 0);
        QVERIFY(backend.canUndo());

        backend.undoDelete();
        QCOMPARE(backend.count(), 1);
        QVERIFY(!backend.canUndo());
        const QModelIndex idx = backend.notes()->index(0, 0);
        QCOMPARE(backend.notes()->data(idx, NoteModel::TextRole).toString(), QString("Keep me"));
    }

    void startPlacingPeelsWrittenNoteAndLeavesFreshBlankOne()
    {
        QTemporaryDir dir;
        Backend backend(dir.filePath("notes.json"));

        // With no notes yet, peel uses the default pad rather than an existing note.
        backend.startPlacing();
        QVERIFY(backend.placing());
        QVERIFY(!backend.placingFromExisting());
        backend.cancelPlacing();

        // Place a first note and write on it.
        const QString firstId = backend.placeNote(120, 260, "#C8E9FF");
        backend.updateText(firstId, "Finish report");

        // Starting a peel lifts the written note from (120, 260) with its text.
        backend.startPlacing();
        QVERIFY(backend.placing());
        QVERIFY(backend.placingFromExisting());
        QCOMPARE(backend.peelingNoteId(), firstId);
        QCOMPARE(backend.peelingNoteText(), QString("Finish report"));
        QCOMPARE(backend.placingOriginX(), 120.0);
        QCOMPARE(backend.placingOriginY(), 260.0);
        QCOMPARE(backend.placingColor(), QString("#C8E9FF"));

        // Canceling keeps the original written note untouched.
        backend.cancelPlacing();
        QCOMPARE(backend.count(), 1);
        QCOMPARE(backend.notes()->data(backend.notes()->index(0, 0), NoteModel::TextRole).toString(),
                 QString("Finish report"));

        // Peeling and placing at (520, 340) moves the written note there and
        // leaves a fresh blank note in its original spot (120, 260).
        backend.startPlacing();
        const QString movedId = backend.placeNote(520, 340);
        QCOMPARE(backend.count(), 2);

        const QModelIndex freshIdx = backend.notes()->index(0, 0);
        QCOMPARE(backend.notes()->data(freshIdx, NoteModel::TextRole).toString(), QString(""));
        QCOMPARE(backend.notes()->data(freshIdx, NoteModel::XRole).toDouble(), 120.0);
        QCOMPARE(backend.notes()->data(freshIdx, NoteModel::YRole).toDouble(), 260.0);

        const QModelIndex movedIdx = backend.notes()->index(1, 0);
        QCOMPARE(backend.notes()->data(movedIdx, NoteModel::IdRole).toString(), movedId);
        QCOMPARE(backend.notes()->data(movedIdx, NoteModel::TextRole).toString(), QString("Finish report"));
        QCOMPARE(backend.notes()->data(movedIdx, NoteModel::XRole).toDouble(), 520.0);
        QCOMPARE(backend.notes()->data(movedIdx, NoteModel::YRole).toDouble(), 340.0);
    }

    void interactiveRegionTracksNotes()
    {
        QTemporaryDir dir;
        Backend backend(dir.filePath("notes.json"));
        QVERIFY(backend.interactiveRegion().isEmpty());

        const QString id = backend.placeNote(100, 200);
        QRegion region = backend.interactiveRegion(0);
        QVERIFY(region.contains(QPoint(150, 250)));
        QVERIFY(!region.contains(QPoint(10, 10)));

        backend.moveNote(id, 500, 400, true);
        region = backend.interactiveRegion(0);
        QVERIFY(!region.contains(QPoint(150, 250)));
        QVERIFY(region.contains(QPoint(550, 450)));
    }

    void themeFallsBack()
    {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QString("black"));
    }

    void themeReadsAccent()
    {
        QTemporaryDir dir;
        QDir(dir.path()).mkpath("theme");
        write(dir.path() + "/theme/colors.toml", "accent = \"#112233\"\n");

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QString("#112233"));
        QCOMPARE(theme.accentForeground(), QString("white"));
    }

    void themeFollowsHyprlandRounding()
    {
#ifdef Q_OS_WIN
        QSKIP("Hyprland rounding is Linux-only");
#endif
        QTemporaryDir dir;
        const QString response = dir.filePath("response.json"), command = dir.filePath("hyprctl");
        write(command, "#!/bin/sh\ncat '" + response.toUtf8() + "'\n");
        QVERIFY(QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        write(response, "{\"int\":0}");

        Theme theme(dir.path(), nullptr, command);
        QCOMPARE(theme.radius(), 0);
        write(response, "{\"int\":6}");
        QTRY_COMPARE(theme.radius(), 6);
    }

    void translatorFallsBackToEnglish()
    {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Delete note").isNull());
    }

    void translatorFollowsLanguageFile()
    {
        QTemporaryDir dir;
        write(dir.path() + "/language", "da\n");
        write(dir.path() + "/da.json", R"({"Delete note": "Slet note"})");

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("da"));
        QCOMPARE(translator.translate("Main", "Delete note"), QString("Slet note"));
    }

private:
    static void write(const QString &path, const QByteArray &contents)
    {
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(contents);
    }
};

QTEST_MAIN(StickiesTests)
#include "stickies_tests.moc"
