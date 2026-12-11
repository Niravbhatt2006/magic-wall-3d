@echo off
echo =======================================================
echo   Magic Wall 3D v2.0 - Build & Install to S23 Ultra
echo =======================================================
echo.

where flutter >nul 2>nul
if %errorlevel% neq 0 (
    echo [ERROR] Flutter SDK not found in PATH.
    echo Tip: Either install Flutter SDK OR push this folder to GitHub to auto-build the APK in the cloud!
    pause
    exit /b 1
)

echo [1/4] Generating Gradle wrapper and syncing Flutter plugins...
call flutter create . --org com.magicwall3d --platforms=android
if exist android\app\src\main\kotlin\com\magicwall3d\magic_wall_3d rmdir /s /q android\app\src\main\kotlin\com\magicwall3d\magic_wall_3d
call flutter pub get

echo [2/4] Compiling arm64-v8a Release APK for Galaxy S23 Ultra (API 36)...
call flutter build apk --release --target-platform android-arm64
if %errorlevel% neq 0 (
    echo [ERROR] Build failed. Check output above.
    pause
    exit /b 1
)

echo [3/4] APK Ready at: build\app\outputs\flutter-apk\app-release.apk
echo.

where adb >nul 2>nul
if %errorlevel% equ 0 (
    echo [4/4] Detecting connected Samsung Galaxy S23 Ultra via ADB...
    adb devices
    adb install -r build\app\outputs\flutter-apk\app-release.apk
) else (
    echo [INFO] ADB not found. Copy build\app\outputs\flutter-apk\app-release.apk to your phone and tap to install!
)

echo.
echo Done!
pause
