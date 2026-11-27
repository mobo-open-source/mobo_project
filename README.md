# Mobo Project

![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Android](https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)
![iOS](https://img.shields.io/badge/iOS-000000?style=for-the-badge&logo=ios&logoColor=white)
![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg?style=for-the-badge)

Mobo Project is a mobile companion for Odoo Project and Timesheets. Built with Flutter, it connects directly to your own Odoo server so teams can manage projects and tasks, track time with a live timer, and log hours from anywhere, all from a fast, native-feeling mobile interface.

## Key Features

### Dashboard
- **At-a-glance overview**: Hours logged today and this week, plus a live view of your running timer.
- **Quick actions**: Start a timer or log hours manually straight from the home screen.

### Project Management
- **Projects**: Browse, search, create, edit, and filter projects with list and kanban views.
- **Project Dashboard**: Overall progress and task breakdown by stage for each project.
- **Milestones**: Track and manage milestones within a project.
- **Stages**: Move projects through your Odoo stages.

### Task Management
- **Task Views**: List, kanban (drag and drop between stages), and a dedicated *My Tasks* view.
- **Full Task Editing**: Update the title, project, assignees, tags, deadline, priority, and details.
- **Attachments**: Attach files or photos to tasks.
- **Smart Filtering & Grouping**: Filter, search, and group tasks to find what matters quickly.

### Timesheets & Time Tracking
- **Live Timer**: Start, pause, resume, and stop a timer against any project or task.
- **Manual Entries & Quick Log**: Log hours you worked earlier with a streamlined entry form.
- **Summaries & Reports**: Review timesheet summaries and reports across periods.
- **Offline Timesheets**: Entries recorded without a connection are saved on the device and synced when you are back online.
- **GPS Location (optional)**: Capture where work was logged, with explicit permission.

### Security & User Experience
- **Biometric Authentication**: Fingerprint or Face ID unlock.
- **App Lock**: An in-app lock screen to protect your data.
- **2-Factor Authentication (2FA)**: Support for Odoo's time-based one-time password (TOTP) login.
- **Secure Credential Storage**: Sessions are kept in the platform's secure storage.
- **Multi-Account & Multi-Company**: Switch between Odoo accounts, databases, and companies.
- **Voice Search & Dictation**: Search and dictate text hands-free.
- **Dark Mode**: A fully themed dark interface.
- **Reset Password**: Request a password reset from the login screen.
- **Odoo Access Rules**: What you can see and edit follows your Odoo user permissions.

## Screenshots

<div>
  <img src="assets/git/1.png" width="200" height="500" style="margin:8px;" />
</div>

## Technology Stack

- **Frontend**: Flutter (Dart)
- **State Management**: Provider
- **Backend Integration**: Odoo RPC (`odoo_rpc`)
- **Local Storage**: Hive (offline cache), Shared Preferences, and Flutter Secure Storage
- **Authentication**: Odoo session management and Local Auth (biometrics)
- **UI Toolkit**: Google Fonts, HugeIcons, Lottie, Shimmer, Skeletonizer, Snake Navigation Bar, Drag and Drop Lists
- **Device Features**: Geolocator, Speech to Text, Image Picker, Video Player

## Requirements

### Odoo Server
- **Odoo 17 or later** is recommended. The app detects the server version at runtime and adapts to field differences between Odoo 16 and earlier, 17, and 18+.
- The following Odoo apps must be installed on your server. The app checks for them at sign-in and tells you if one is missing:
  - **Project** (`project`)
  - **Timesheets** (`hr_timesheet`)

### Development
- Flutter SDK (latest stable) with Dart SDK `^3.9.2`
- Android Studio or VS Code
- Xcode (for iOS builds, macOS only)

## Getting Started

1. **Clone the repository**
   ```bash
   git clone https://github.com/mobo-open-source/mobo_project.git
   cd mobo_project
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Run the application**
   ```bash
   flutter run
   ```

### Release builds (Android)

Release signing is optional for local development: without a keystore, `flutter run --release` falls back to the debug key. To produce a properly signed build, create `android/key.properties` (this file is git-ignored and must never be committed):

```properties
storePassword=<your store password>
keyPassword=<your key password>
keyAlias=<your key alias>
storeFile=<path to your keystore .jks>
```

## Usage

1. **Open the app** on your device.
2. **Enter your Odoo server URL.**
3. **Select a database** for your company.
4. **Sign in** with your Odoo credentials (and your 2FA code if enabled).
5. **Start working**: manage projects and tasks, run the timer, and log your hours.

## Contributing

We welcome contributions to improve Mobo Project!
1. Fork the project.
2. Create your feature branch (`git checkout -b feature/NewFeature`).
3. Commit your changes (`git commit -m 'Add NewFeature'`).
4. Push to the branch (`git push origin feature/NewFeature`).
5. Open a Pull Request.

Please read our [Code of Conduct](CODE_OF_CONDUCT.md) before participating.

## Maintainers

**Team Mobo at Cybrosys Technologies**
- Email: [mobo@cybrosys.com](mailto:mobo@cybrosys.com)
- Website: [cybrosys.com/mobo](https://www.cybrosys.com/mobo/)

## License

This project is licensed under the Apache License 2.0. See the [LICENSE](LICENSE) file for the full text.

It depends on third-party packages released under permissive licenses (MIT, BSD, Apache 2.0), plus a small number of MPL-2.0 packages used only by Linux desktop plugins. See [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) for details.
