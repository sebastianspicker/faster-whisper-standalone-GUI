# Security Policy

> **This repository is archived.** It no longer accepts issues, pull requests or security reports, and no fixes will be released. You are welcome to fork it; see [ARCHIVE.md](ARCHIVE.md).

This project is **provided as is** and is **no longer actively maintained**. For maintained alternatives, see [Alternatives](README.md#alternatives).

## For forks

These rules protect the user. Keep them when you change the code:

- Only `.exe` files are started, and arguments are passed as a list.
- An engine outside the usual places is started only after the user has confirmed it. It is not even looked up before that.
- The engine runs in its own folder, not in the folder of the recording.
- An existing transcript is replaced only after the user has confirmed it.
- XAML can run code, so it is loaded only from the `UI` folder.
- Only `http` and `https` links are opened.

The external program Faster-Whisper-XXL is not part of this repository. Its publisher provides no checksums, so download it only from the page linked in the README.
