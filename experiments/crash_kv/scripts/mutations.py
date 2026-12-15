"""Transform the same source for extraction and disposable Ada replay."""

FAULTS = {
    "early_snapshot": "journal",
    "skip_checkpoint": "journal",
    "early_clear": "journal",
    "early_publish": "shadow",
    "no_log_flush": "journal",
    "no_commit_flush": "journal",
    "no_home_flush": "journal",
    "no_bank_flush": "shadow",
}


def mutate(source, fault):
    if not fault:
        return source

    def replace(old, new):
        if source.count(old) != 1:
            raise ValueError(f"expected one site for {fault}")
        return source.replace(old, new)

    publish = "Device.Write (1, 1);"
    flush = "Device.Flush;"
    if fault == "early_snapshot":
        source = replace("      Device.Write (1, 2);\n", "")
        first = "Device.Write (7, Target (1));"
        return replace(first, f"Device.Write (1, 2);\n      {first}")
    if fault == "early_publish":
        source = replace(f"         {publish}\n", "")
        first = "Device.Write (5, Target (1));"
        return replace(first, f"{publish}\n         {first}")
    if fault == "skip_checkpoint":
        return replace(
            "      Checkpoint;\n      Device.Write (2, K);", "      Device.Write (2, K);"
        )
    if fault == "early_clear":
        copy = "Device.Write (Device.D (2) + 3, Device.D (3));"
        clear = "Device.Write (1, 0);"
        return replace(
            f"{copy}\n         {flush}\n         {clear}",
            f"{clear}\n         {flush}\n         {copy}",
        )
    if fault == "no_home_flush":
        copy = "Device.Write (Device.D (2) + 3, Device.D (3));"
        return replace(f"{copy}\n         {flush}", copy)
    if fault == "no_log_flush":
        return replace(f"{flush}\n      {publish}", publish)
    if fault == "no_commit_flush":
        return replace(f"{publish}\n      {flush}", publish)
    if fault == "no_bank_flush":
        return replace(f"{flush}\n         {publish}", publish)
    raise ValueError(fault)
