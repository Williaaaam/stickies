#pragma once

#include <QObject>

class QQuickWindow;
class QScreen;
class Backend;

class LayerShellController : public QObject {
    Q_OBJECT

public:
    explicit LayerShellController(Backend *backend, bool forceWindowMode = false, QObject *parent = nullptr);

    void attachBoard(QQuickWindow *window);
    void attachOverlay(QQuickWindow *window);

    static QScreen *preferredLaptopScreen();

private:
    void configureBoardLayer(QQuickWindow *window);
    void configureOverlayLayer(QQuickWindow *window);
    void updateBoardMask();
    void syncOverlayVisibility();

    Backend *m_backend = nullptr;
    QQuickWindow *m_board = nullptr;
    QQuickWindow *m_overlay = nullptr;
    bool m_useLayerShell = false;
    bool m_useNativeDesktop = false;
};
