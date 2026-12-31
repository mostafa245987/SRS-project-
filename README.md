# DriveCare (AutoCare)
Car maintenance management system, SRS semester project.

## Repository layout
- **APP/**: latest DriveCare Flutter mobile client (Android/iOS).
- **SERVER/**: Node.js/Express REST API, MySQL database migrations, customer symptom chat, technician diagnostic demo, and tests.
- **DASHBOARD/**: React/TypeScript web dashboard, including CSV and PDF report export.
- **ERD/**: previously published, sanitized MySQL schema.

## Run locally
Install Flutter, Node.js and MySQL 8. Import the schema in ERD and apply the migrations in SERVER/db/migrations in order. Configure a local SERVER/.env from .env.example; set database credentials and Gemini API key locally, never in Git. Start the server with npm ci and npm start inside SERVER. The app's API configuration is in APP/lib/api; the default points to the existing hosted API. For a local Android-emulator backend use flutter pub get, adb reverse tcp:3000 tcp:3000, then flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3000 inside APP. For the dashboard, configure DASHBOARD/.env from its .env.example, then npm ci and npm run dev.

Technician diagnostics are demonstration models, not a validated replacement for professional diagnosis. Payments are simulated. The database dump retained here is a sanitized schema, not a copy of production data.

Private development seed/setup scripts, signed builds, credentials, local environment files, generated caches and imported research datasets are intentionally excluded. The old AutoCare revision remains on main.
