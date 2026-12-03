# Mobo Todo

![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Android](https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)
![iOS](https://img.shields.io/badge/iOS-000000?style=for-the-badge&logo=ios&logoColor=white)
![Odoo](https://img.shields.io/badge/Odoo-16%20%E2%80%93%2020-blueviolet?style=for-the-badge&logo=odoo&logoColor=white)
![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg?style=for-the-badge)

Mobo Todo is a Flutter mobile app for Odoo's **To-do** app. It connects to your
Odoo server and lets you create, organise and complete your personal tasks and
their activities from your phone — with the same data you see in the Odoo web
client.

## What's New

- **Odoo 20 support** — works with Odoo 16, 17, 18, 19 and 20. Field and
  API differences between releases (task priority scale, open/closed task
  state, the `mobile` field removed in 19, the new binary/image format in 20)
  are handled per server version.
- **Two-factor authentication** — accounts protected by Odoo's TOTP 2FA can
  sign in; the code is entered in the app.
- **Rich-text task descriptions** — a formatting editor for task notes, with
  headings, lists and checklists preserved as Odoo HTML.
- **Filter & Group By** on the task list, plus search and pagination.
- **Multiple accounts** — keep several Odoo accounts signed in and switch
  between them.
- **Offline awareness** — the app tells you when the device or the server is
  unreachable instead of failing silently, and keeps what you typed.
- **Refreshed UI** with full dark mode.

## Features

### Tasks
- **Dashboard** — counts of all, pending and completed tasks, tasks by
  priority, and quick views for Today, This Week and This Month.
- **Task list** — search, filter, group by stage, priority or deadline, and
  page through your tasks.
- **Create and edit tasks** — title, assignees, tags, personal stage, priority,
  deadline and a rich-text description.
- **Mark as done** directly from the task card.

### Activities
- Schedule activities on a task (type, assignee, due date, summary, note).
- See overdue, today and planned activities at a glance; mark them done or
  cancel them.

### Account & Security
- **Two-factor (TOTP) login** and **password reset** from the login screen.
- **Biometric app lock** — fingerprint / Face ID.
- Passwords are kept in the platform's secure storage (Keychain / Keystore).
- **Multi-account** switching; requests run in the context of the companies
  your Odoo user is allowed to access.
- Only internal users with access to tasks can sign in; portal users are
  refused with a clear message.

### Profile & Settings
- View and edit your Odoo profile, including your photo.
- Dark mode, language, timezone and currency preferences.
- Help & support links.

## Screenshots

<div>
  <img src="assets/git/1.png" width="200" alt="Dashboard" style="margin:8px;" />
  <img src="assets/git/2.png" width="200" alt="Task list" style="margin:8px;" />
  <img src="assets/git/3.png" width="200" alt="Task activities" style="margin:8px;" />
  <img src="assets/git/4.png" width="200" alt="Edit task" style="margin:8px;" />
</div>

## Technology Stack

- **Framework**: Flutter (Dart)
- **State management**: Provider
- **Odoo integration**: [`odoo_rpc`](https://pub.dev/packages/odoo_rpc) (JSON-RPC) and plain HTTP for the 2FA login flow
- **Local database**: Isar Community (accounts and companies)
- **Secure storage**: flutter_secure_storage
- **Rich text**: flutter_quill (editor) and flutter_html (rendering)
- **Authentication**: local_auth (biometrics), flutter_inappwebview (2FA fallback)
- **UI**: Snake navigation bar, HugeIcons, Google Fonts (Manrope), Lottie, Shimmer
- **Networking**: http, connectivity_plus

## Getting Started

### Prerequisites
- Flutter SDK, stable channel (the lockfile was resolved with Flutter 3.44; Dart ≥ 3.9.2 is required)
- An Odoo 16 – 20 server with the **To-do** (`project_todo`) or **Project** app installed
- Android Studio or VS Code; Xcode for iOS builds

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/mobo-open-source/mobo_todo.git
   cd mobo_todo
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Run the application**
   ```bash
   flutter run
   ```

The generated Isar code (`*.g.dart`) is committed. Regenerate it only after
changing an Isar model:

```bash
dart run build_runner build --delete-conflicting-outputs
```

### Running the tests

```bash
flutter test
```

## Configuration

1. **Server connection**: on first launch, enter your Odoo server URL and pick the database.
2. **Authentication**: sign in with your Odoo login and password. If the account uses two-factor authentication, you will be asked for the code.
3. **Modules**: the To-do (`project_todo`) or Project app must be installed, and the user must be an internal user with access to tasks.

## Permissions

| Permission | Purpose |
|---|---|
| **Internet** | Communicate with your Odoo server |
| **Camera / Photo library** | Take or choose a profile picture |
| **Biometrics** | Fingerprint / Face ID app lock |

## Build Release

### Android

Release builds are signed with the key described in `android/key.properties`,
which is not part of the repository. Create it with your own keystore:

```properties
storePassword=<keystore password>
keyPassword=<key password>
keyAlias=<key alias>
storeFile=<absolute path to your .jks file>
```

Without this file, `flutter build` falls back to the debug key so a local
release build still installs — such a build cannot be published to the Play Store.

```bash
flutter build apk --release        # APK
flutter build appbundle --release  # App Bundle for the Play Store
```

### iOS
```bash
flutter build ios --release
```
Then open `ios/Runner.xcworkspace` in Xcode, set your own signing team and
bundle identifier, and archive.

## Usage

1. Launch **Mobo Todo**.
2. Enter your **Odoo server URL** (e.g. `https://your-odoo-domain.com`) and select the **database**.
3. Sign in with your **Odoo credentials** (and your 2FA code, if enabled).
4. Optionally turn on the **biometric app lock** in Settings.
5. Manage your tasks and activities.

## Troubleshooting

### Login failed
- Check the server URL, including `https://`.
- Make sure the right database is selected.
- Make sure the user is an internal user with access to tasks.

### Cannot reach the server
- A server on a local network (e.g. `192.168.x.x`) is only reachable while the device is on the same Wi-Fi or VPN.
- Check that the Odoo server is running and reachable from a browser on the device.

### No data loading
- Check your internet or VPN connection.
- Check the server logs for access-rights errors.

### Biometric lock not working
- Make sure a fingerprint or face is enrolled on the device.
- Turn the app lock off and on again in Settings.

## Security Notes

- **TLS certificates are not verified.** To work with on-premise Odoo servers that
  use self-signed certificates, the app accepts any server certificate when it
  lists databases and during sign-in (including two-factor sign-in). Connect only
  over networks you trust, and prefer a server with a valid certificate.
- Passwords are stored in the platform's secure storage (Keychain / Keystore),
  never in plain preferences.
- To report a security issue, email [mobo@cybrosys.com](mailto:mobo@cybrosys.com)
  instead of opening a public issue.

## Roadmap

- [ ] **Push notifications** for task assignments and upcoming deadlines
- [ ] **Task discussions** — read and post chatter messages
- [ ] **Time tracking** synced to Odoo Timesheets
- [ ] **Saved custom filters** for projects, tags and deadlines
- [ ] **Home-screen widgets** for today's tasks on Android and iOS

## Maintainers

Developed and maintained by **Team Mobo** at [Cybrosys Technologies](https://www.cybrosys.com).

📧 [mobo@cybrosys.com](mailto:mobo@cybrosys.com)

## Contributing

Contributions are welcome!
1. Fork the project.
2. Create a feature branch (`git checkout -b feature/NewFeature`).
3. Commit your changes (`git commit -m 'Add NewFeature'`).
4. Push to the branch (`git push origin feature/NewFeature`).
5. Open a Pull Request.

Please read the [Code of Conduct](CODE_OF_CONDUCT.md) before contributing.

## License

This project is licensed under the **Apache License 2.0** — see [LICENSE](LICENSE).
It uses third-party packages under the Apache 2.0, MIT and BSD licenses; see
[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) for the full list.
The bundled **Yaro Rg Bold** font is a commercial font licensed to Cybrosys and is
not covered by the Apache License — see THIRD_PARTY_LICENSES.md before reusing it.
