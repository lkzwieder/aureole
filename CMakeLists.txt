cmake_minimum_required(VERSION 3.21)
project(aureole LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus Test)

# Everything but main.cpp, shared by the app and the tests, so each source
# compiles once and a new file in src/ needs no line here.
file(GLOB aureole_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM aureole_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(aureole_core STATIC ${aureole_sources})
target_include_directories(aureole_core PUBLIC src)
target_link_libraries(aureole_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus)
target_compile_options(aureole_core PUBLIC -Wall -Wextra)

add_executable(aureole src/main.cpp src/resources.qrc)
target_link_libraries(aureole PRIVATE aureole_core)

# The tests load the real Main.qml, so they carry the resources too.
enable_testing()
add_executable(aureole_tests tests/aureole_tests.cpp src/resources.qrc)
target_link_libraries(aureole_tests PRIVATE aureole_core Qt6::Test)
add_test(NAME aureole_tests COMMAND aureole_tests)
set_tests_properties(aureole_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS aureole RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/aureole.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/aureole.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES LICENSE THIRD_PARTY_NOTICES DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/aureole)
install(CODE "
  if(NOT EXISTS \"$ENV{HOME}/.config/BraveSoftware/Brave-Browser/NativeMessagingHosts/com.gnomon.browser.json\"
     AND NOT EXISTS \"$ENV{HOME}/.config/google-chrome/NativeMessagingHosts/com.gnomon.browser.json\"
     AND NOT EXISTS \"$ENV{HOME}/.config/chromium/NativeMessagingHosts/com.gnomon.browser.json\")
    message(STATUS \"Aureole: browser extension not installed. To see which webs take your time, run: gnomon browser install\")
  endif()
")
