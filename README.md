<p align="center">
  <img src=".github/assets/banner.svg" alt="DocumentApp: read, edit, sign, scan and convert documents on your phone" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Dart-%5E3.11.0-0175C2?style=flat-square&logo=dart&logoColor=white" alt="Dart SDK constraint ^3.11.0">
  <img src="https://img.shields.io/badge/Platforms-Android_|_iOS-3DDC84?style=flat-square" alt="Platforms Android | iOS">
  <img src="https://img.shields.io/badge/Version-0.1.0-4B8BFF?style=flat-square" alt="Version 0.1.0">
</p>

<p align="center">
  <a href="#preview">Screens</a> ·
  <a href="#features">Features</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="docs/privacy-data-flow.md">Privacy</a>
</p>

<p align="center">
  <img src="https://skillicons.dev/icons?i=flutter,dart,kotlin,swift" alt="Built with flutter, dart, kotlin, swift">
</p>

**DocumentApp** opens, edits, signs, scans and converts Word, Excel, PowerPoint and PDF files. The work happens on
the device: there is no app backend, no account and no conversion server.

<a id="preview"></a>

## 📚 Inside the mobile workspace

The Flutter workspace opens a budget spreadsheet and a slide deck from the bundled templates.

<table>
  <tr>
    <td align="center" width="25%"><a href=".github/assets/home.png"><img src=".github/assets/home.png" alt="Recent documents" width="212"></a></td>
    <td align="center" width="25%"><a href=".github/assets/create.png"><img src=".github/assets/create.png" alt="Create or import" width="212"></a></td>
    <td align="center" width="25%"><a href=".github/assets/tools.png"><img src=".github/assets/tools.png" alt="Conversion and PDF" width="212"></a></td>
    <td align="center" width="25%"><a href=".github/assets/templates.png"><img src=".github/assets/templates.png" alt="Templates" width="212"></a></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Recent documents</b></sub></td>
    <td align="center"><sub><b>Create or import</b></sub></td>
    <td align="center"><sub><b>Conversion and PDF</b></sub></td>
    <td align="center"><sub><b>Templates</b></sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="33%"><a href=".github/assets/business-budget.png"><img src=".github/assets/business-budget.png" alt="Budget spreadsheet" width="280"></a></td>
    <td align="center" width="33%"><a href=".github/assets/event-wedding.png"><img src=".github/assets/event-wedding.png" alt="Project presentation" width="280"></a></td>
    <td align="center" width="33%"><a href=".github/assets/education-research.png"><img src=".github/assets/education-research.png" alt="Presentation layout" width="280"></a></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Budget spreadsheet</b></sub></td>
    <td align="center"><sub><b>Project presentation</b></sub></td>
    <td align="center"><sub><b>Presentation layout</b></sub></td>
  </tr>
</table>

<details>
<summary>Explore file sources, templates and settings</summary>

<table>
  <tr>
    <td align="center" width="33%"><a href=".github/assets/files.png"><img src=".github/assets/files.png" alt="Import sources" width="280"></a></td>
    <td align="center" width="33%"><a href=".github/assets/career.png"><img src=".github/assets/career.png" alt="Career templates" width="280"></a></td>
    <td align="center" width="33%"><a href=".github/assets/settings.png"><img src=".github/assets/settings.png" alt="Preferences" width="280"></a></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Import sources</b></sub></td>
    <td align="center"><sub><b>Career templates</b></sub></td>
    <td align="center"><sub><b>Preferences</b></sub></td>
  </tr>
</table>

</details>

<details>
<summary>Explore bundled Word, PowerPoint and Excel templates</summary>

<a id="templates"></a>

## 🗃️ Start with a template

<table>
  <tr>
    <td width="33%" align="center"><a href="assets/templates/previews/business-letter.png"><img src="assets/templates/previews/business-letter.png" width="220" alt="Bundled business letter template preview"></a></td>
    <td width="33%" align="center"><a href="assets/templates/previews/business-presentation.png"><img src="assets/templates/previews/business-presentation.png" width="220" alt="Bundled business presentation template preview"></a></td>
    <td width="33%" align="center"><a href="assets/templates/previews/business-budget.png"><img src="assets/templates/previews/business-budget.png" width="220" alt="Bundled business budget template preview"></a></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Word · Business letter</b></sub></td>
    <td align="center"><sub><b>PowerPoint · Presentation</b></sub></td>
    <td align="center"><sub><b>Excel · Budget</b></sub></td>
  </tr>
</table>

<p align="center"><sub>Bundled template artwork, not screenshots of the running editor.</sub></p>

</details>

<a id="features"></a>

## ✨ Features

| | |
| --- | --- |
| 📝 **Word** | Offline editor with images, tables, comments, track changes, drawing, autosave and recovery |
| 📊 **Excel** | Grid editing with a formula engine, styles, sheets and ranges |
| 📽️ **PowerPoint** | Slide view with shape and chart previews, and slide edits |
| 📕 **PDF** | Markup, signing, text redaction, export |
| 📷 **Scan** | Crop, rotate and reorder pages, then save them as a PDF |
| 🔎 **OCR** | English and Vietnamese models bundled in the app, with searchable PDF or text output |
| ☁️ **Cloud** | Optional Google Drive and Dropbox import and upload, off until you configure it |

> [!NOTE]
> The app is in active development. DOCX to PDF is tested on Android only so far, and complex Word layouts may not match
> exactly. The limits are written down in [DOCX to PDF](docs/docx-to-pdf.md) and [offline OCR](docs/offline-ocr.md).

<a id="getting-started"></a>

## 🚀 Getting started

```bash
flutter pub get
flutter run -d <device-id>
```

Android and iOS are the supported targets. iOS builds need macOS with Xcode.
Use a Flutter installation with Dart matching the [SDK constraint](pubspec.yaml).

```bash
flutter analyze
flutter test
```

## 🏗️ How it is organized

```mermaid
flowchart TD
  UI["Screens and editors<br/>lib/src"] --> E[Document engines]
  E --> D["docx"]
  E --> X["xlsx"]
  E --> P["pptx"]
  E --> F["pdf"]
  E --> S["scan and OCR"]
  D & X & P --> O["ooxml<br/>shared Office package reader"]
  UI --> K["Core: files, drafts, edit history<br/>lib/core"]
```

| Path | Contents |
| --- | --- |
| `lib/core/` | Models, storage, file service and edit commands |
| `lib/design_system/` | Design tokens and shared widgets |
| `lib/engines/` | One engine per format, plus scanning and OCR |
| `lib/src/` | Screens, navigation and editors |
| `docs/` | Architecture, decisions, privacy and licenses |

## 📚 Documentation

[Codebase summary](docs/codebase-summary.md) ·
[Architecture decisions](docs/architecture-decisions.md) ·
[Design guidelines](docs/design-guidelines.md) ·
[Privacy and data flow](docs/privacy-data-flow.md) ·
[Package licenses](docs/package-license-matrix.md)
