# crash_kv

This is a bounded crash-consistency language experiment, not a disk database.
Read README.md for the device assumptions before strengthening any claim.

- `src/device.adb` deliberately has SPARK_Mode Off: it is the trusted process
  crash simulator and file I/O boundary. Its contracts are assumptions.
- `tests/driver.adb` is ordinary Ada test scaffolding.
- Edit `src/store.ads.in` and `journal/store.adb.in`, then run `make generate`.
  Their Ada outputs are generated and committed. The custom Crash_* aspects
  are a restricted textual prototype, not supported SPARK syntax.
- Both backends must prove and pass crash tests after a contract change.
  No standing unproved checks, assumptions in proof bodies, or suppressions.
- Format/check both scenarios through `../../tools/format-repo .`, once with
  default settings and once with `-XBACKEND=journal`. If formatting changes a
  generated file, mirror the layout into its template and check generation.
- `make negative` expects specific failed crash VCs in temporary copies;
  compilation failures do not count as successful negative controls.
- Keep the common transaction clients independent of Device and Recovery.
  The synchronous proof treats Flush as a no-op. The buffered models use
  the explicit barriers in both Store bodies. Rerun
  `make -C ../../apps/spark_bmc test-crash` after protocol changes.
