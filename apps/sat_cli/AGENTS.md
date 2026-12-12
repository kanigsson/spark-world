# spark-sat

Keep the CLI a thin I/O adapter. Changes to the DIMACS grammar or the solver
belong in [spark_sat](../../libs/spark_sat/README.md). Exercise both builds
through the same Python oracle. Keep assertion-enabled inputs small because
checking the solver contract can itself enumerate assignments.
