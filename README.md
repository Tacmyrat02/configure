# Relay Configurator 🚀

Automate your VPS relay setup for V2Ray/Xray and GOST in seconds. This Flutter application provides a one-click solution for optimizing your server and syncing configuration links to a remote Gitee repository.

## Features ✨

*   **VPS Optimization**: Automatically enables BBR acceleration and optimizes network parameters.
*   **V2Ray/Xray Setup**: Installs and configures a VLESS server with HTTP headers.
*   **GOST Relay**: Sets up a transparent tunnel to forward traffic to blocked hosts.
*   **Auto-Sync**: Automatically updates your configuration file on Gitee.
*   **Modern UI**: Sleek dark mode design with real-time process logging.

## Getting Started 🛠️

### Prerequisites

*   Flutter SDK (Support for Android, iOS, and Linux)
*   A VPS running a clean installation of Ubuntu/Debian.
*   SSH access (Root credentials).

### Configuration

1.  Copy the `.env.example` file to `.env`:
    ```bash
    cp .env.example .env
    ```
2.  Fill in your Gitee credentials and preferred VLESS UUID:
    ```env
    GITEE_OWNER=your_username
    GITEE_REPO=your_repo
    GITEE_TOKEN=your_access_token
    GITEE_PATH=config.txt
    FIXED_VLESS_UUID=your_uuid
    ```

### Running the App

```bash
flutter run
```

## Security Note 🔒

Sensitive information such as API tokens and private repository details are stored in the `.env` file, which is excluded from version control for your security.

## License 📄

This project is licensed under the MIT License.
