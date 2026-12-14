// stickies — desktop sticky notes that stay on your Omarchy background.

#include <QCommandLineParser>
#include <QGuiApplication>
#include <QIcon>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QUrl>
#include <unistd.h>

#include "backend.h"
#include "layershell.h"
#include "theme.h"
#include "translator.h"

namespace {

QString instanceSocketName() {
    return QStringLiteral("omarchy-stickies-%1").arg(::getuid());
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
    QGuiApplication app(argc, argv);
    app.setApplicationName("stickies");
    app.setApplicationVersion("0.1.0");

    // Matches the window to stickies.desktop, so the compositor and launcher
    // pick up the installed icon.
    app.setDesktopFileName("stickies");
    app.setWindowIcon(QIcon::fromTheme("stickies"));

    QCommandLineParser parser;
    parser.setApplicationDescription("Desktop sticky notes that stay on your Omarchy background.");
    parser.addHelpOption();
    parser.addVersionOption();

    QCommandLineOption daemonOption("daemon", "Start silently in the background and restore saved notes.");
    QCommandLineOption newOption("new", "Peel a new sticky note to place on the desktop.");
    QCommandLineOption windowOption("window", "Run in regular windows instead of Wayland layer-shell.");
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
    QObject::connect(&app, &QGuiApplication::aboutToQuit, &backend, &Backend::saveNow);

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

    if (triggerNew)
        backend.startPlacing();

    return app.exec();
}
