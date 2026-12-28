#pragma once

#include <QFontDatabase>
#include <QGuiApplication>

// A page in a test's bare window draws in the panel's font, as Main.qml's
// window has it. The machine's own is narrower on a Mac and wider on a bare
// Debian, so what fits in it says nothing about the panel. False without Inter.
inline bool usePanelFont()
{
    const QString inter = QStringLiteral("Inter"); // Theme.fontFamily
    QGuiApplication::setFont(QFont(inter));
    return QFontDatabase::hasFamily(inter);
}
