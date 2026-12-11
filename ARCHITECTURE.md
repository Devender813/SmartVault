# SmartVault — Technical Architecture

## 1. Technology Stack

| Component | Technology |
|---|---|
| Framework | Flutter |
| Programming Language | Dart |
| UI | Material 3 |
| State Management | Riverpod |
| Local Database | SQLite |
| Android Integration | Kotlin / Platform Channels |
| Windows Integration | Dart / Native Windows APIs |
| Archive Processing | Compatible archive libraries |
| Document Generation | PDF, DOCX and PPTX libraries |
| Automation | GitHub Actions |

## 2. Application Architecture

SmartVault will follow a modular, feature-based architecture.

```text
SmartVault/
│
├── android/
├── windows/
│
├── lib/
│   ├── main.dart
│   ├── app.dart
│   │
│   ├── core/
│   │   ├── theme/
│   │   ├── constants/
│   │   ├── navigation/
│   │   ├── services/
│   │   └── utilities/
│   │
│   ├── features/
│   │   ├── dashboard/
│   │   ├── file_manager/
│   │   ├── archive_manager/
│   │   ├── document_studio/
│   │   ├── duplicate_manager/
│   │   ├── storage_analyzer/
│   │   ├── converter/
│   │   └── settings/
│   │
│   ├── shared/
│   │   ├── widgets/
│   │   ├── models/
│   │   └── components/
│   │
│   └── platform/
│       ├── android/
│       └── windows/
│
├── test/
├── docs/
├── .github/
│   └── workflows/
│
├── pubspec.yaml
└── README.md
```

## 3. Core Modules

### Dashboard
Responsible for:
- Storage overview.
- Quick actions.
- Recent files.
- Favorites.
- Navigation.

### File Manager
Responsible for:
- Directory navigation.
- File operations.
- File search.
- Sorting and filtering.
- File previews.

### Archive Manager
Responsible for:
- Archive creation.
- Extraction.
- Password handling.
- Archive inspection.
- Progress reporting.

### Document Studio
Responsible for:
- PDF generation.
- DOCX generation.
- PPTX generation.
- Image and text processing.

### Duplicate Manager
Responsible for:
- File hashing.
- Duplicate grouping.
- Safe deletion.

### Storage Analyzer
Responsible for:
- Storage statistics.
- Large file detection.
- Cleanup suggestions.
- Storage visualization.

## 4. Platform Abstraction

The application will use shared interfaces for file operations.

Android:
- Storage Access Framework.
- Scoped storage.
- Android document picker.
- Platform-specific permissions.

Windows:
- Native filesystem access.
- Folder selection.
- File permissions.
- Drag and drop.

Platform-specific implementation will remain separate from shared business logic.

## 5. Data Management

SQLite will store:
- User preferences.
- Favorite files.
- Recent file history.
- Processing history.
- Application settings.

SmartVault will not store copies of user files in its database.

## 6. Security and Reliability

- Validate file paths.
- Prevent accidental overwrites.
- Confirm destructive operations.
- Handle corrupted archives.
- Handle interrupted operations.
- Process sensitive files locally.
- Never silently delete user data.

## 7. Automated Builds

GitHub Actions will eventually automate:

- Flutter dependency installation.
- Dart formatting checks.
- Automated tests.
- Android APK compilation.
- Windows application compilation.
- Release artifact generation.

## 8. Development Principles

- Modular architecture.
- Reusable components.
- Clean code.
- Cross-platform compatibility.
- Strong error handling.
- Data privacy.
- Performance optimization.

---

**SmartVault — Your files. Your space. Your control.**
