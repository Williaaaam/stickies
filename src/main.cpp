// stickies — desktop sticky notes that stay on your desktop background.

#include <QAction>
#include <QApplication>
#include <QCommandLineParser>
#include <QCryptographicHash>
#include <QDir>
#include <QIcon>
#include <QLocalServer>
#include <QLocalSocket>
#include <QMenu>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSystemTrayIcon>
#include <QUrl>

#ifdef Q_OS_UNIX
#include <unistd.h>
#endif

#include "backend.h"
#include "layershell.h"
#include "theme.h"
#include "translator.h"

namespace {

QString instanceSocketName() {
#ifdef Q_OS_UNIX
    return QStringLiteral("omarchy-stickies-%1").arg(::getuid());
#else
    const QByteArray homeHash = QCryptographicHash::hash(
        QDir::homePath().toUtf8(), QCryptographicHash::Sha256).toHex().left(12);
    return QStringLiteral("omarchy-stickies-%1").arg(QString::fromLatin1(homeHash));
#endif
}

QIcon appIcon() {
    QIcon icon = QIcon::fromTheme("stickies");
    if (icon.isNull())
        icon = QIcon(QStringLiteral(":/icons/stickies.png"));
    return icon;
}

bool notifyRunningInstance(const QByteArray &command) {
    QLocalSocket socket;
    socket.connectToServer(instanceSocketName());
    if (!socket.waitForConnected(250))
        return false;
    socket.write(command);
    socket.flush();
    socket.waitForBytesWritten(250);
    socket.disconnectFromServer();
    return true;
}

} // namespace

int main(int argc, char *argv[]) {
    QApplication app(argc, argv);
    app.setApplicationName("stickies");
    app.setApplicationDisplayName("Stickies");
    app.setApplicationVersion("0.1.0");

    // Matches the window to stickies.desktop on Linux, so the compositor and
    // launcher pick up the installed icon.
    app.setDesktopFileName("stickies");
    const QIcon icon = appIcon();
    app.setWindowIcon(icon);

    QCommandLineParser parser;
    parser.setApplicationDescription("Desktop sticky notes that stay on your desktop background.");
    parser.addHelpOption();
    parser.addVersionOption();

    QCommandLineOption daemonOption("daemon", "Start silently in the background and restore saved notes.");
    QCommandLineOption newOption("new", "Peel a new sticky note to place on the desktop.");
    QCommandLineOption windowOption("window", "Run in regular windows instead of desktop background mode.");
    parser.addOption(daemonOption);
    parser.addOption(newOption);
    parser.addOption(windowOption);
    parser.process(app);

    const bool daemonMode = parser.isSet(daemonOption);
    const bool windowMode = parser.isSet(windowOption);
    const bool triggerNew = !daemonMode || parser.isSet(newOption);

    // Single instance: if the board is already running, ask it to peel a new
    // sticky note (or exit silently when invoked with --daemon).
    if (!windowMode) {
        if (notifyRunningInstance(triggerNew ? "new\n" : "ping\n"))
            return 0;
    }

    QQuickStyle::setStyle("Material");

    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    Backend backend;
    QObject::connect(&app, &QCoreApplication::aboutToQuit, &backend, &Backend::saveNow);

    QLocalServer server;
    if (!windowMode) {
        QLocalServer::removeServer(instanceSocketName());
        if (server.listen(instanceSocketName())) {
            QObject::connect(&server, &QLocalServer::newConnection, &backend, [&server, &backend] {
                while (QLocalSocket *client = server.nextPendingConnection()) {
                    QObject::connect(client, &QLocalSocket::readyRead, &backend, [client, &backend] {
                        const QByteArray payload = client->readAll();
                        if (payload.contains("new"))
                            backend.startPlacing();
                    });
                    QObject::connect(client, &QLocalSocket::disconnected, client, &QLocalSocket::deleteLater);
                }
            });
        }
    }

    QQmlApplicationEngine engine;
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.rootContext()->setContextProperty("windowMode", windowMode);

    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    auto *boardWindow = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    auto *overlayWindow = boardWindow ? boardWindow->findChild<QQuickWindow *>("peelOverlayWindow") : nullptr;

    LayerShellController layerShell(&backend, windowMode);
    layerShell.attachBoard(boardWindow);
    layerShell.attachOverlay(overlayWindow);

#if defined(Q_OS_WIN) || defined(Q_OS_MACOS)
    QMenu trayMenu;
    QSystemTrayIcon trayIcon(icon);
    if (!windowMode && QSystemTrayIcon::isSystemTrayAvailable()) {
        app.setQuitOnLastWindowClosed(false);

        QAction *newNoteAction = trayMenu.addAction(QStringLiteral("New Sticky Note"));
        QObject::connect(newNoteAction, &QAction::triggered, &backend, [&backend] {
            backend.startPlacing();
        });

        QAction *undoAction = trayMenu.addAction(QStringLiteral("Undo Delete"));
        undoAction->setEnabled(backend.canUndo());
        QObject::connect(&backend, &Backend::undoChanged, undoAction, [&backend, undoAction] {
            undoAction->setEnabled(backend.canUndo());
        });
        QObject::connect(undoAction, &QAction::triggered, &backend, &Backend::undoDelete);

        trayMenu.addSeparator();

        QAction *quitAction = trayMenu.addAction(QStringLiteral("Quit Stickies"));
        QObject::connect(quitAction, &QAction::triggered, &app, &QCoreApplication::quit);

        trayIcon.setContextMenu(&trayMenu);
        trayIcon.setToolTip(QStringLiteral("Stickies"));

#ifdef Q_OS_WIN
        QObject::connect(&trayIcon, &QSystemTrayIcon::activated, &backend,
                         [&backend](QSystemTrayIcon::ActivationReason reason) {
                             if (reason == QSystemTrayIcon::Trigger)
                                 backend.startPlacing();
                         });
#endif
        trayIcon.show();
    }
#endif

    if (triggerNew)
        backend.startPlacing();

    return app.exec();
}
