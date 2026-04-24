# MemosQuick

Natywna aplikacja macOS do błyskawicznego dodawania notatek i zrzutów ekranu do [Memos](https://usememos.com/) — samoobsługowego serwera notatek.

## Funkcje

- **Panel notatki** (`⌘⌥N`) — szybki panel unoszący się nad innymi oknami
- **Szybki screenshot** (`⌘⌥S`) — zaznacz obszar i zapisz bezpośrednio do Memos
- **Wklej ze schowka** (`⌘⌥V`) — tekst lub obrazek ze schowka prosto do Memos
- **Drag & Drop** — przeciągnij obrazek na panel
- **Tagowanie AI** — automatyczne tagi przez Claude (Anthropic) lub ChatGPT (OpenAI)
- **Wybór modelu AI** — claude-haiku / claude-sonnet / claude-opus / gpt-4o-mini / gpt-4o
- **Własny prompt** — edytowalny prompt do generowania tagów
- **Przypięte tagi** — szybkie tagi jednym kliknięciem
- **Podgląd Markdown** — przełącznik edytor/podgląd w panelu
- **Licznik znaków** — widoczny w panelu notatki
- **Ostatnie notatki** — 5 ostatnich notatek w menu (prawy klik na ikonie)
- **Statystyki dnia** — liczba notatek z dzisiaj w menu
- **macOS Services** — "Dodaj do Memos" w menu kontekstowym zaznaczonego tekstu

## Wymagania

- macOS 13.0 (Ventura) lub nowszy
- Serwer [Memos](https://usememos.com/) (self-hosted lub cloud)
- Xcode Command Line Tools (do kompilacji ze źródeł)

## Instalacja

### Gotowy DMG
Pobierz najnowszy plik `.dmg` z [Releases](../../releases) i przeciągnij aplikację do folderu Applications.

> Przy pierwszym uruchomieniu kliknij prawym przyciskiem myszy → **Otwórz** (Gatekeeper).

### Kompilacja ze źródeł

```bash
git clone https://github.com/kuba-str/MemosQuick.git
cd MemosQuick

SDK=$(xcrun --sdk macosx --show-sdk-path)

swiftc \
  MemosQuick/App/AppDelegate.swift \
  MemosQuick/App/MemosQuickApp.swift \
  MemosQuick/Core/HotkeyManager.swift \
  MemosQuick/Core/ScreenshotManager.swift \
  MemosQuick/Core/WindowManager.swift \
  MemosQuick/Features/QuickCapture/QuickCapturePanel.swift \
  MemosQuick/Features/QuickCapture/QuickCaptureView.swift \
  MemosQuick/Features/QuickCapture/QuickCaptureViewModel.swift \
  MemosQuick/Features/Settings/SettingsView.swift \
  MemosQuick/Networking/ClaudeAPIClient.swift \
  MemosQuick/Networking/MemosAPIClient.swift \
  MemosQuick/Networking/Models/ClaudeModels.swift \
  MemosQuick/Networking/Models/MemoModels.swift \
  MemosQuick/Networking/OpenAIAPIClient.swift \
  MemosQuick/Storage/AppSettings.swift \
  -sdk "$SDK" \
  -target arm64-apple-macos13.0 \
  -framework SwiftUI -framework AppKit \
  -framework UserNotifications -framework Carbon \
  -framework Security -framework UniformTypeIdentifiers \
  -o MemosQuick_binary
```

Następnie skopiuj binarny plik do istniejącego bundla aplikacji lub utwórz strukturę `.app` ręcznie.

## Konfiguracja

1. Uruchom aplikację — pojawi się ikona w menu barze
2. Prawy klik → **Ustawienia...**
3. Wpisz URL serwera Memos i token API
4. Opcjonalnie: skonfiguruj klucz API Claude lub OpenAI dla automatycznego tagowania

Token API Memos znajdziesz w: `Memos → Ustawienia → Token dostępu`

## Skróty klawiszowe

| Skrót | Akcja |
|-------|-------|
| `⌘⌥N` | Otwórz panel notatki |
| `⌘⌥S` | Szybki screenshot |
| `⌘⌥V` | Wklej tekst ze schowka |
| `⌘Return` | Zapisz notatkę (gdy panel otwarty) |
| `Esc` | Zamknij panel |

## Licencja

MIT
