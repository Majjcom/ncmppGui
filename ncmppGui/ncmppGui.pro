QT       += core gui
android: QT += androidextras

greaterThan(QT_MAJOR_VERSION, 4): QT += widgets

CONFIG += c++17

# The following define makes your compiler emit warnings if you use
# any Qt feature that has been marked deprecated (the exact warnings
# depend on your compiler). Please consult the documentation of the
# deprecated API in order to know how to port your code away from it.
DEFINES += QT_DEPRECATED_WARNINGS

# You can also make your code fail to compile if it uses deprecated APIs.
# In order to do so, uncomment the following line.
# You can also select to disable deprecated APIs only up to a certain version of Qt.
#DEFINES += QT_DISABLE_DEPRECATED_BEFORE=0x060000    # disables all the APIs deprecated before Qt 6.0.0

include(material-ui/material-ui.pri)

SOURCES += \
    main.cpp \
    src/mainwindow.cpp \
    src/ncmdump.cpp \
    src/base64.cpp \
    src/pkcs7.cpp \
    src/qlistwidget_withdrop.cpp \
    src/unlocker.cpp \
    src/getpath.cpp \
    src/unlockrunner.cpp

HEADERS += \
    src/base64.h \
    src/mainwindow.h \
    src/ncmdump.h \
    src/pkcs7.h \
    src/qlistwidget_withdrop.h \
    src/unlocker.h \
    src/getpath.h \
    src/unlockrunner.h

FORMS += \
    ui/mainwindow.ui

#QMAKE_CXXFLAGS += \
#    -std:c++17

# Default rules for deployment.
qnx: target.path = /tmp/$${TARGET}/bin
else: unix:!android: target.path = /opt/$${TARGET}/bin
!isEmpty(target.path): INSTALLS += target

win32: LIBS += \
    -L$$PWD/ext/lib/ -llibssl_static \
    -L$$PWD/ext/lib/ -llibcrypto_static

# macOS 使用 Homebrew 安装的 OpenSSL（keg-only，需要显式指定路径）
macx {
    QMAKE_INFO_PLIST = $$PWD/../macos/Info.plist
    OPENSSL_PREFIX_CANDIDATES = \
        /opt/homebrew/opt/openssl@3 \
        /opt/homebrew/opt/openssl \
        /opt/homebrew/opt/openssl@4 \
        /usr/local/opt/openssl@3 \
        /usr/local/opt/openssl \
        /usr/local/opt/openssl@4
    for(prefix, OPENSSL_PREFIX_CANDIDATES) {
        isEmpty(OPENSSL_PREFIX):exists($$prefix/include/openssl/aes.h) {
            OPENSSL_PREFIX = $$prefix
        }
    }
    !isEmpty(OPENSSL_PREFIX) {
        INCLUDEPATH += $$OPENSSL_PREFIX/include
        DEPENDPATH += $$OPENSSL_PREFIX/include
        LIBS += -L$$OPENSSL_PREFIX/lib -lcrypto
        QMAKE_RPATHDIR += $$OPENSSL_PREFIX/lib
        # 项目使用的是 OpenSSL 底层 AES 接口，在 OpenSSL 3+ 中已被标记为废弃
        DEFINES += OPENSSL_SUPPRESS_DEPRECATED
    } else {
        error("未找到 OpenSSL，请先执行 brew install openssl@3")
    }
}

# ext/include 中附带的是 Windows/Android 用的 OpenSSL 1.1.1 头文件，不能用于 macOS
win32|android: INCLUDEPATH += $$PWD/ext/include
win32|android: DEPENDPATH += $$PWD/ext/include

INCLUDEPATH += $$PWD/material-ui

win32:!win32-g++: PRE_TARGETDEPS += \
    $$PWD/ext/lib/libssl_static.lib \
    $$PWD/ext/lib/libcrypto_static.lib
android: include(E:/Android/android-sdk-windows/android_openssl/openssl_use_armv8.pri)

android: DISTFILES += \
    android/AndroidManifest.xml \
    android/build.gradle \
    android/gradle/wrapper/gradle-wrapper.jar \
    android/gradle/wrapper/gradle-wrapper.properties \
    android/gradlew \
    android/gradlew.bat \
    android/res/values/libs.xml

ANDROID_PACKAGE_SOURCE_DIR = $$PWD/android
#android: include(E:/Android/android-sdk-windows/android_openssl/openssl.pri)
android: ANDROID_MIN_SDK_VERSION = 28
android: ANDROID_TARGET_SDK_VERSION = 31

DISTFILES += \
    android/gradle.properties
