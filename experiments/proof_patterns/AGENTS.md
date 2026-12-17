# Proof patterns

Keep the checked-in sources fully proved. Generate alternatives in scratch
with `alternatives.py`.

- In `src/`, change proof guidance only. Preserve the public specifications,
  models and computation. Name the one obligation per example allowed to reach
  the step limit in `replay.py`. Document successful alternatives too.
- In `api/`, vary only the selected public contract. Prove equivalence on the
  model domain and keep the implementation, clients and their guidance fixed.
  All variants must prove in the default replay.

Run `make test flow prove` and `make replay` after changes. Record the
budgets and tool versions alongside the findings. Keep paths in local.mk
and raw results outside Git.
