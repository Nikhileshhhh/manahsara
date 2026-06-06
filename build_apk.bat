@echo off
echo Building ManahSara APK with API Key...
echo.

:: Load API key from .env file
for /f "tokens=2 delims==" %%a in ('findstr /i "GEMINI_API_KEY" .env') do set GEMINI_API_KEY=%%a

if "%GEMINI_API_KEY%"=="" (
    echo ERROR: GEMINI_API_KEY not found in .env file
    echo Please create a .env file with: GEMINI_API_KEY=your_key_here
    pause
    exit /b 1
)

echo API Key found: %GEMINI_API_KEY:~0,10%...
echo.

:: Build the APK
flutter build apk --dart-define=GEMINI_API_KEY=%GEMINI_API_KEY%

echo.
echo Build complete! APK is at: build\app\outputs\flutter-apk\app-release.apk
pause
