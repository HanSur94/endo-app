// FROZEN SCHEMA HISTORY: DO NOT EDIT ANYTHING IN THIS FOLDER (issue #35).
//
// # Frozen schema history: do not edit
//
// Everything in this folder describes stores that shipped builds have already written:
//
// - `SchemaV1` … `SchemaV6` and the `SchemaV1.*` model classes in `Models/` are exactly what App Store
//   1.0.0 to 1.1.0 wrote (schema V6). The six versions share one set of classes because that is what
//   those builds were compiled from; the classes have not changed since 1.0.0.
// - SwiftData identifies a store's schema version by a hash over these definitions. Changing a property,
//   a default or a class name here makes the hash differ from the stores on users' devices, and opening
//   them then fails ("unknown model version").
//
// Rules:
//
// 1. Never edit a file in this folder (comments included, to keep reviews simple).
// 2. The app works with the LIVE types of the current schema (`CurrentSchema`, see `SchemaV7.swift`).
// 3. For the next schema change: copy the then-current live models into a new frozen folder under their
//    version (`SchemaV7.*` stays as it is), declare `SchemaV8` with its own nested model classes, add a
//    migration stage, move `CurrentSchema`, and extend `ShippedStoreMigrationTests`.
// 4. `Tests/EndoAppTests/Fixtures/shipped-1.1.0-v6.store` is a store written by the 1.1.0 definitions.
//    `ShippedStoreMigrationTests` opens it on every test run; it fails if this folder drifts.
//
// CloudKit record types are named `CD_<class name>` (`CD_DayEntry`, …). A live class must keep the class
// name of the frozen class it continues, or its records become a new, empty record type.
