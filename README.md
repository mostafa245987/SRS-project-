# AutoCare

AutoCare is a car maintenance center app built with Flutter, Express, and MySQL. It supports customer, service advisor, technician, and administrator workflows.

- **Customer:** vehicle and appointment views, repair tracking, estimate decisions, and invoices.
- **Advisor:** customer and vehicle intake, appointment check-in, estimates, assignment, and handover.
- **Technician:** assigned jobs, checklists, work logs, and parts requests.
- **Admin:** workshop overview, employee management, and service and parts catalogs.

## Run locally

Install Flutter, a supported Node.js LTS release, and MySQL 8. Create a new development schema and a dedicated database account. Import the schema in ERD/Car_Maintenance_Center_Final.sql into that empty schema, then apply the files in SERVER/db/migrations/ in order. The separate stored-procedure correction in SERVER/db/staging/ was tested in staging; review it before applying it to any existing database.

From SERVER/, run npm ci, copy .env.example to .env, and supply your local database settings and a generated signing secret. Run npm start. No private seed accounts or databases are included.

From APP/, run flutter pub get and flutter run. Offline Demo Mode is available without an API. For a live build, set API_BASE_URL to a URL reachable by your device. For Android USB debugging, adb reverse tcp:3000 tcp:3000 can make a local API reachable over 127.0.0.1. Hosted Android releases require an HTTPS API and your own Android signing credentials.

## Checks

- From APP/: flutter analyze and flutter test.
- From SERVER/: npm test (the isolated suite requires locally installed MySQL tools).

The repository contains source code and schema definitions, not live database records, deployment credentials, signing files, or APKs. Hosted payment endpoints do not process real payments.
