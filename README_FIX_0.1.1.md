# Familyapp 0.1.1+2

- Store: explicit non-null integer transaction results for enqueue, cache replacement and legacy writes, including duplicate enqueue.
- FamilyApi: explicit boolean results for master data, delivery and reminders; order retry checks server document before validating mutable master data.
- Order form: checks owner/kind on recovery and checks local queue before reporting failure. Existing database and transaction IDs preserved.
- Existing GitHub Pages workflow publishes on push to main; no Firebase rules or backend changes.

Validation: Node backend tests 16/16 passed. Flutter SDK unavailable in editing environment; Flutter compilation and real Safari/SQLite/Firestore tests remain required.

Copy contents into existing repository without deleting .git or local configuration. Commit and push. Check both Actions workflows and Pages deployment. On the same phone, reopen the web app, check pending sync and existing orders before re-entering the failed receipt. Do not clear website data because pending operations may be stored locally. Test a new receipt, retry same operation, confirm once, and verify inventory/debt only once. Test offline then reconnect, master edits, delivery and reminders.
