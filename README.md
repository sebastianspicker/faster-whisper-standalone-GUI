<picture>
  <source media="(prefers-color-scheme: dark)" srcset="UI/Assets/wordmark-dark.svg">
  <img src="UI/Assets/wordmark-light.svg" alt="Mitschrift" height="48">
</picture>

# Mitschrift

> **Archived proof of concept.** This repository is no longer maintained and is provided "as is", without warranty or support. It shows that local, offline speech transcription on Windows can be done with open-source software (faster-whisper) behind a simple GUI, instead of buying a transcription service. **Alternatives:** [Buzz](https://github.com/chidiwilliams/buzz), [Vibe](https://github.com/thewh1teagle/vibe), [whisper.cpp](https://github.com/ggml-org/whisper.cpp), [MacWhisper](https://goodsnooze.gumroad.com/l/macwhisper). See [Alternatives](#alternatives).

A Windows application that converts speech in audio and video files into text. It provides a simple graphical interface; no command-line knowledge is needed. The interface is in English or German, following the display language of Windows.

> _Claude was used to polish and proof-read the code and documentation of this repository._

<details>
<summary>Status and limitations</summary>

**Project status: archived proof of concept.** Review the external program and test it with your setup before reuse; you are responsible for adapting it. The window was redesigned in December 2026. Its logic is tested, but the new window **has not yet been run on Windows**.

**Disclaimer.** Automated transcripts and translations can contain errors. Verify
important wording against the original recording; you are responsible for deciding
whether the output is suitable for your purpose.

</details>

**What it does:** choose or drop a recording, press **Transcribe**, and get a text file, a subtitle file or an English translation.

**What happens to your data:** the recording is processed on your computer and is not uploaded. The first time you use a quality level, its model is downloaded from huggingface.co (150 MB to 3.1 GB). Transcripts are saved in the folder you see in the window; if that folder syncs with a cloud service, so do they.

## Setup

You need Windows 10 or later and about 7 GB of free disk space.

1. **PowerShell 7.4 or later.** Install the current version (7.6 is supported until 2028) from [Microsoft](https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-windows).
2. **Mitschrift.** On GitHub choose **Code > Download ZIP**. **Before you extract it**, right-click the ZIP file, choose **Properties**, tick **Unblock** and press **OK**. Otherwise Windows blocks the scripts inside. Then extract it into a folder of your own, for example in Documents.
3. **Faster-Whisper-XXL**, the program that does the transcription. Download the Windows version from the [release page](https://github.com/Purfview/whisper-standalone-win/releases/tag/Faster-Whisper-XXL) (a `.7z` archive of about 1.4 GB; if Windows cannot open it, use [7-Zip](https://www.7-zip.org/)). Extract it and move the whole folder `Faster-Whisper-XXL` into the Mitschrift folder. The `.exe` file alone does not work.

Then double-click **Start Mitschrift.cmd**. A console window opens as well; keep it open, because closing it ends the transcription.

## Use

1. Drag a recording into the window or choose one.
2. Choose the spoken language if you know it. Automatic detection can be wrong.
3. Press **Transcribe**. The window shows the elapsed time; the console window shows a progress bar. The computer stays awake until the end.
4. Open the transcript, or show it in its folder.

| Setting | Meaning |
|---|---|
| Quality | `medium` is the default. `turbo` is much faster than the large models but cannot translate. `large-v2` and `large-v3` are slow without an NVIDIA graphics card. `base` is for drafts. |
| Result format | Plain text (`.txt`), subtitles (`.srt`) or web subtitles (`.vtt`) |
| Save location | The folder of the recording or another one. An existing transcript is only replaced after you confirm it. |
| Advanced settings | Processor or NVIDIA graphics card, translation into English, and the search parameters of the engine |

## Troubleshooting

- **"cannot be loaded" or "is not digitally signed"**: Windows blocked the downloaded files. Delete the extracted folder, unblock the ZIP file as described in step 2 and extract it again. Changing the execution policy of the computer is not necessary.
- **The transcription engine is missing**: the folder `Faster-Whisper-XXL` must be inside the Mitschrift folder, with all its contents.
- **The first run fails**: the model could not be downloaded. Check the internet connection and the free disk space. The engine folder must be writable.
- **Errors with the graphics card**: choose the processor under **Advanced settings**. The CUDA libraries come with the engine; only the NVIDIA driver must be up to date.
- **A problem was reported although the transcript exists**: the engine can crash while closing, after it has saved the transcript. Check that the text covers the recording to the end.

## Settings file (optional)

To change the defaults of the window, copy `run_faster_whisper_xxl.config.json.example` to `run_faster_whisper_xxl.config.json` and edit it. All keys are optional. The window tells you if the file cannot be read or contains invalid entries.

| Key | Values | Default |
|---|---|---|
| `ExecutablePath` | Name or path of the engine. Relative paths start at the Mitschrift folder. In JSON, double every backslash: `"C:\\Tools\\Faster-Whisper-XXL\\faster-whisper-xxl.exe"` | `faster-whisper-xxl.exe` |
| `Device` | `cpu`, `cuda` | `cpu` |
| `Language` | A [Whisper language code](https://github.com/openai/whisper/blob/main/whisper/tokenizer.py) such as `de`; empty for automatic detection | empty |
| `Model` | `base`, `medium`, `turbo`, `large-v2`, `large-v3` | `medium` |
| `OutputFormat` | `txt`, `srt`, `vtt` | `txt` |
| `Task` | `transcribe`, `translate` (into English) | `transcribe` |
| `BestOf`, `BeamSize` | 1 to 10 | 3, 5 |
| `Patience` | 0.1 to 2.0 | 1.0 |
| `Temperature` | 0.0 to 1.0 | 0.0 |
| `PlayConfirmationSound` | `true`, `false` | `false` |
| `ShowCliProgress` | Accepted for older files, no effect: the progress bar is always on, because without it the engine prints the transcript in the console | |
| `UseInputDirectoryAsOutput` | `true` saves next to the recording, `false` asks for a folder | `true` |

The engine is looked up in the Mitschrift folder, in its subfolder `Faster-Whisper-XXL`, and then on `PATH`. Only `.exe` files are started. If `ExecutablePath` is more than a plain name, the window asks once per session whether you trust that program.

## Automation

When the window closes, the script writes one object per attempted run to the pipeline, including runs that were rejected before the engine started:

```powershell
pwsh -NoProfile -STA -Command '.\run_faster_whisper_xxl.ps1 | Export-Csv -NoTypeInformation -Path .\transcription-runs.csv -Append'
```

The properties, always in this order:

- `InputFile`, `OutputDirectory`, `Device`, `Language`, `Model`, `OutputFormat`, `Task`
- `BestOf`, `BeamSize`, `Patience`, `Temperature`
- `PlaySound`, `ShowCliProgress`
- `Executable`, `StartTime`, `EndTime`, `DurationSeconds`, `ExitCode`, `Succeeded`, `ErrorMessage`

`Succeeded` means that the engine wrote a new transcript. It no longer depends on `ExitCode`, which the engine does not set reliably. `ExitCode` is empty when the engine was never started. `Get-Help .\run_faster_whisper_xxl.ps1 -Full` describes every property.

## How it works

```mermaid
flowchart LR
  user((User))
  subgraph pwsh [pwsh STA session]
    script[run_faster_whisper_xxl.ps1]
    ui[UI: Controller, Platform, XAML]
    module[FasterWhisperStandaloneGui]
  end
  config[("config.json<br/>(optional)")]
  engine[faster-whisper-xxl.exe]
  files[("txt / srt / vtt")]
  pipeline[[PowerShell pipeline]]
  user -->|recording, settings| ui
  script -->|opens| ui
  ui -->|calls public functions| module
  module -->|reads defaults| config
  module -->|"ProcessStartInfo + args"| engine
  engine -->|writes| files
  module -.->|"checks for a new file"| files
  ui -.->|"polls HasExited every 250 ms"| engine
  script -->|"run summaries on close"| pipeline
```

A run goes through three module functions. `Initialize-FasterWhisperRun` checks everything before anything starts: options, language, trust in a custom engine, the recording, whether the output folder is writable, and whether a transcript would be replaced. `Invoke-FasterWhisperRun` starts the process. `Complete-FasterWhisperRun` decides the outcome from the exit code and from whether a new transcript exists. A failed check still produces a summary.

The engine runs in its own folder and shares the console window. During a run, closing the window asks whether to stop; the window closes once the engine has ended.

```
├── Start Mitschrift.cmd              Double-click to open
├── run_faster_whisper_xxl.ps1        Entry point: requirements, window, pipeline output
├── run_faster_whisper_xxl.config.json.example
├── UI/
│   ├── Controller.ps1                What the window does; no WPF types
│   ├── Platform.ps1                  Everything that needs Windows: XAML, theme, dialogs, Explorer
│   ├── Text.ps1, Strings.*.psd1      Interface text in English and German
│   ├── *.xaml                        Window, dialog, styles and one colour file per theme
│   └── Assets/                       Icon, mark and wordmark
├── Module/                           Configuration, checks, process, summary; loads on any system
└── .github/                          CI and Dependabot
```

Put new checks and process logic in the module, one function per file. Every interface text needs an entry in both `Strings` files.

### Checks

In a git clone; the ZIP download leaves out the files for development.

| Action | Command |
|--------|---------|
| Lint | `pwsh -NoProfile -Command 'Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 -EnableExit'` |
| Load the window (Windows only) | `pwsh -NoProfile -STA -File ./.github/window-check.ps1` |

CI runs both on pull requests. There is no build step.

## Security

Do not include secrets or personal data in issues, logs or test files. See [SECURITY.md](SECURITY.md) and the [archive notice](ARCHIVE.md).

## Alternatives

These projects are maintained and cover the same task.

| Project | What it is | Type | Link |
|---------|------------|------|------|
| Buzz | Offline Whisper transcription GUI, cross-platform | open source | [GitHub](https://github.com/chidiwilliams/buzz) |
| Vibe | Local transcription app, cross-platform, whisper.cpp | open source | [GitHub](https://github.com/thewh1teagle/vibe) |
| whisper.cpp | C/C++ Whisper port with GUIs built on it | open source | [GitHub](https://github.com/ggml-org/whisper.cpp) |
| MacWhisper | Native macOS Whisper transcription app | commercial | [Gumroad](https://goodsnooze.gumroad.com/l/macwhisper) |

## License

MIT. See `LICENSE`. Faster-Whisper-XXL is a separate program with its own terms and is not part of this repository.
