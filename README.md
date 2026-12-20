# AI Model Status

A KDE Plasma 6 widget that tells you at a glance whether your AI models are working, under high demand, or out of quota.

Add your own models and API keys, and the widget pings each one on a timer. The panel icon shows the worst status across all of them, and a popup shows every model with a history bar.

![screenshot](https://github.com/user/repo/blob/main/screenshot.jpg)


## Features

- **Live status per model**: Working, High demand, Quota limit reached, Unavailable (bad API key / error), or Checking.
- **Panel icon reflects the worst state**, so a problem is visible without opening the popup.
- **Two providers supported**:
  - **OpenAI-compatible** APIs (`/v1/chat/completions`), which also covers OpenRouter, local servers, and similar.
  - **Google Gemini** (`generateContent`).
- **Custom base URL** per model, so you can point at any compatible endpoint.
- **Saved API keys**: store a key once and reuse it across many models.
- **Check history**: a bar of recent results per model, plus an uptime percentage and counts of working / high demand / unavailable checks on the detail page.
- **Readable errors**: raw API error bodies are cleaned into one short sentence, with a "retry in ..." hint when the provider supplies one.
- **Desktop notifications** (optional, per model) when a model goes down, comes back up, or hits high demand.
- **Automatic checks** with presets (1, 5, 10, 15, 30 minutes, 1 hour) or a custom interval in seconds, minutes, or hours (minimum 10 seconds).
- **Per-model auto-check toggle**, so you can exclude models from timed checks and test them manually.
- **Fast Gemini pings**: sends the smallest possible thinking config so checks don't wait for the model to reason, and retries without it if the API rejects it.
- **State survives restarts**: the last known statuses and history are cached, so the panel is correct right after `plasmashell` restarts.
- **Customisable**: pick your own panel icon and resize the popup (400-1400 px wide, 360-1200 px tall).

## Requirements

- KDE Plasma **6.0** or newer
- Network access to the providers you want to monitor

## Installation

### From source

```bash
git clone https://github.com/Kwame-Otieno/AI-Model-Status.git
cd AI-Model-Status
kpackagetool6 --type Plasma/Applet --install .
```

To update after pulling changes:

```bash
kpackagetool6 --type Plasma/Applet --upgrade .
```

To uninstall:

```bash
kpackagetool6 --type Plasma/Applet --remove org.bumblebeex.modelstatus
```

Then right-click your panel or desktop, choose **Add or Manage Widgets**, and search for **AI Model Status**.

If the widget doesn't show up or doesn't pick up changes, restart the shell:

```bash
kquitapp6 plasmashell && kstart plasmashell
```

### Quick test without installing

```bash
plasmoidviewer -a .
```

(`plasmoidviewer` is in the `plasma-sdk` package on most distributions.)

## Usage

1. Open the widget popup and click **API keys** to save a key (name, provider, optional base URL, key).
2. Click **Add** to add a model: give it a display name, choose the provider, enter the **model ID**, and select a saved key or enter one directly.
3. Press **Check all**, or open a model and press **Check now**.
4. Click a model to see its status detail and check history.

> **Use the API model ID, not the display name.** For example `gemini-2.0-flash`, not "Gemini 2.0 Flash". The widget warns you if the provider reports an unknown model name.

### Status meanings

| Status | Meaning |
| --- | --- |
| Working | The model answered the test request. |
| High demand | The provider is overloaded or rate limiting (e.g. HTTP 503 / 429). Usually temporary. |
| Quota limit reached | Billing or quota exhausted. The widget shows the retry time when the API gives one. |
| Unavailable (bad API key) | The key was rejected or is missing. |
| Unavailable | Any other error. The detail text shows the cleaned message. |

## Settings

Right-click the widget and choose **Configure AI Model Status...**:

- Enable or disable automatic checks and set the interval
- Use a custom panel icon instead of the default robot
- Set the popup width and height

## Privacy and security

- Models, keys, statuses, and history are stored in your local Plasma config for the widget (`~/.config/plasma-org.kde.plasma.desktop-appletsrc`).
- **API keys are stored in plain text** in that file. Use keys with limited scope or budget, and don't share that file.
- Requests go directly from your machine to the provider you configured. Nothing is sent anywhere else.
- Each check sends a minimal test request, which may count against your usage or quota.

## Project structure

```
.
├── metadata.json              # Plasma applet metadata
└── contents/
    ├── config/
    │   ├── main.xml           # Config schema (models, keys, timers, size)
    │   └── config.qml         # Settings categories
    ├── images/
    │   ├── robot.svg          # Default widget icon
    │   ├── openai.svg
    │   └── google.svg
    └── ui/
        ├── main.qml                   # State, persistence, HTTP checks, notifications
        ├── CompactRepresentation.qml  # Panel icon
        ├── FullRepresentation.qml     # Popup with the model list
        ├── ModelRow.qml               # One row in the list
        ├── ModelDetail.qml            # Detail page and check history
        ├── ModelForm.qml              # Add / edit a model
        ├── KeysPage.qml               # Saved API keys
        ├── configGeneral.qml          # General settings page
        └── status.js                  # Pure helpers: state labels, error parsing, history
```

`main.qml` owns all state and network logic. The representations are plain views that receive `models` and `statuses` and send requests back to it.

## Contributing

Issues and pull requests are welcome. If a provider returns an error the widget classifies wrongly, please open an issue with the (key-free) error text.

## License

MIT. See [LICENSE](LICENSE).
