# ManahSara Environment Setup

## Required API Keys

### Gemini API Key
Get your key from: https://makersuite.google.com/app/apikey

### Running the App

**Development (Chrome/Web):**
```bash
flutter run -d chrome --dart-define=GEMINI_API_KEY=your_gemini_key_here
```

**Development (Android):**
```bash
flutter run --dart-define=GEMINI_API_KEY=your_gemini_key_here
```

**Release Build:**
```bash
flutter build apk --dart-define=GEMINI_API_KEY=your_gemini_key_here
```

## VS Code Launch Configuration

Add to `.vscode/launch.json`:
```json
{
  "configurations": [
    {
      "name": "Flutter Dev",
      "type": "dart",
      "request": "launch",
      "program": "lib/main.dart",
      "toolArgs": [
        "--dart-define=GEMINI_API_KEY=your_key_here"
      ]
    }
  ]
}
```

## Important Security Notes

- **NEVER** commit API keys to git
- **NEVER** hardcode keys in source files
- Use `--dart-define` for all builds
- Keep this file private (it's in .gitignore)
