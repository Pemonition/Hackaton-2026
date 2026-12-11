# SignalX Flutter preview

This workspace contains a neutral first preview: account registration/sign-in, a profile request, backend readiness status, and empty product modules. It does not define the challenge workflow or fabricate signal data.

```powershell
flutter pub get
flutter analyze
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080
```

For production, the container build injects the same-origin API URL. When running a separate local Flutter server, set `API_BASE_URL` to the local Java API URL. The JWT is persisted with `shared_preferences` (in `localStorage` on web) and revalidated through `/api/me` when the app starts. Signing out or receiving a `401` clears the saved token.
