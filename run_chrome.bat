@echo off
echo Starting ManahSara on Chrome with API Key...

:: Load API key from .env file
for /f "tokens=2 delims==" %%a in ('findstr /i "GEMINI_API_KEY" .env') do set GEMINI_API_KEY=%%a

if "%GEMINI_API_KEY%"=="" (
    echo ERROR: GEMINI_API_KEY not found in .env file
    pause
    exit /b 1
)

flutter run -d chrome --dart-define=GEMINI_API_KEY=%GEMINI_API_KEY%
