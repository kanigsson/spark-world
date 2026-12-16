# Proof patterns

Keep the checked-in sources fully proved. Generate alternatives in scratch
with `alternatives.py`. Change proof guidance only, preserving the public
specifications, models and computation.

For each example, name the one obligation allowed to reach the step limit
in `replay.py`. A successful alternative is a result worth documenting.
Run `make test flow prove` and `make replay` after changes. Record the
budgets and tool versions alongside the findings. Keep paths in local.mk
and raw results outside Git.
