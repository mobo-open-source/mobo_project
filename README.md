# Mobo Project

![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Android](https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)
![iOS](https://img.shields.io/badge/iOS-000000?style=for-the-badge&logo=ios&logoColor=white)
![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg?style=for-the-badge)

Mobo Project is a professional mobile companion for Odoo Project and Timesheets, designed to seamlessly integrate with Odoo and empower teams to plan work and track time with efficiency and precision. Built with Flutter, it offers a high-performance, intuitive interface for managing projects and tasks, running timers, and logging hours directly from your mobile device.

## Key Features

### Dashboard
- **At-a-Glance Overview**: Total projects, open tasks, time logged today, and hours this week in live-updating cards.
- **Weekly Goal**: Track your logged hours against a 40-hour weekly target.
- **Weekly Performance**: A day-by-day chart of the hours you have logged.
- **Quick Actions**: Start a timer, log hours, or jump to your tasks straight from the home screen.
- **Running Timer**: See the timer you are currently tracking, with pause and stop controls.

### Project Management
- **Projects**: Browse, search by project name or customer, filter, create, and edit projects.
- **Kanban Board**: Visualize each project's tasks by stage and drag cards between stages.
- **Project Dashboard**: Overall progress and a task breakdown by stage for each project.
- **Milestones**: Track and manage milestones within a project.

### Task Management
- **Flexible Views**: Switch between list and kanban views, and between *My Tasks*, *All Tasks*, and *Sub Tasks*.
- **Full Task Editing**: Update the title, project, assignees, tags, deadline, priority, and details.
- **Attachments**: Attach files or photos to tasks.
- **Start Timer from a Task**: Begin tracking time on any task with a single tap.
- **Smart Filtering & Grouping**: Filter, search, and group tasks to find what matters quickly.

### Timesheets & Time Tracking
- **Timer Recording**: Start, pause, resume, and stop a timer against any project or task.
- **Manual Recording**: Log hours you worked earlier with a streamlined entry form.
- **Timesheet History**: Search and filter your entries, with pagination for large datasets.
- **Summaries & Reports**: Review timesheet summaries and reports across periods.
- **Offline Timesheets**: Entries recorded without a connection are saved on the device and synced when you are back online.
- **GPS Location (optional)**: Capture where work was logged, with explicit permission.

### Security & User Experience
- **Biometric Authentication**: Secure and fast login using Fingerprint or Face ID.
- **2-Factor Authentication (2FA)**: Support for Time-based One-Time Password (TOTP) for enhanced security.
- **App Lock**: An additional in-app lock screen to safeguard your data.
- **Secure Credential Storage**: Sessions are kept in the platform's secure storage.
- **User Access Control**: Permission-based access governed by Odoo's user group settings.
- **Switch Account**: Quickly swap between multiple Odoo accounts and databases.
- **Multi-Company Support**: Easily switch between different company profiles.
- **Voice Search & Dictation**: Search and dictate text hands-free.
- **Password Reset**: Request a password reset from the login screen.
- **Dark Mode**: Fully optimized dark theme for comfortable usage.

## Screenshots

<div>
  <img src="assets/readme/1.png" width="200" height="500" style="margin:8px;" />
  <img src="assets/readme/2.png" width="200" height="500" style="margin:8px;" />
  <img src="assets/readme/3.png" width="200" height="500" style="margin:8px;" />
  <img src="assets/readme/4.png" width="200" height="500" style="margin:8px;" />
  <img src="assets/readme/5.png" width="200" height="500" style="margin:8px;" />
  <img src="assets/readme/6.png" width="200" height="500" style="margin:8px;" />
  <img src="assets/readme/7.png" width="200" height="500" style="margin:8px;" />
</div>

## Technology Stack

Mobo Project is built using modern technologies to ensure reliability and performance:

- **Frontend**: Flutter (Dart)
- **State Management**: Provider
- **Local Storage**: Hive (offline cache), Shared Preferences & Flutter Secure Storage
- **Backend Integration**: Odoo RPC
- **Authentication**: Local Auth (Biometrics) & Odoo Session Management
- **UI Toolkit**: Google Fonts, HugeIcons, Lottie, Shimmer, Skeletonizer, Snake Navigation Bar, Drag and Drop Lists
- **Device Features**: Geolocator, Speech to Text, Image Picker

## Supported Odoo Versions

- Designed for **Odoo 17 and later**. The app detects the server version at runtime and adapts to field differences between Odoo 16 and earlier, 17, and 18+.
- The following Odoo apps must be installed on your server. The app checks for them at sign-in and tells you if one is missing:
  - **Project** (`project`)
  - **Timesheets** (`hr_timesheet`)

## Getting Started

### Prerequisites
- Flutter SDK (Latest Stable, Dart SDK ^3.9.2)
- Odoo Instance (v17 or higher recommended) with the Project and Timesheets apps installed
- Android Studio or VS Code
- Xcode (for iOS builds, macOS only)

### Installation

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

To get started with Mobo Project:

1. **Open the App**: Launch Mobo Project on your mobile device.
2. **Setup Server**: Enter your Odoo server URL.
3. **Select Database**: Choose the appropriate database for your company.
4. **Login**: Enter your Odoo credentials (including 2FA if enabled).
5. **Start Working**: Manage your projects and tasks, run the timer, and log your hours.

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

This project is primarily licensed under the Apache License 2.0.
It also includes third-party components licensed under:
- MIT License
- BSD License
- Mozilla Public License 2.0 (MPL-2.0), used only by Linux desktop plugins

See the [LICENSE](LICENSE) file for the main license and [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) for details on included dependencies and their respective licenses.
