Binary Ion 1.0 fixtures from https://github.com/amazon-ion/ion-tests at revision
9ba472a9b8afb49db6c839665ce9aea81fcf3e40. Original relative paths are retained.
The Apache-2.0 license is in LICENSE; manifest.json records every SHA-256.

The good/item1.10n fixture imports an external shared symbol table. With no
catalog configured, the reader must report MISSING_SYMBOL_TABLE explicitly.
It must not guess text or report success after dropping the symbols.
