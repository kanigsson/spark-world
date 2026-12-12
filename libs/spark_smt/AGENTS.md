# spark_smt

Keep the theory contracts independent of any concrete parser. The Boolean
solver has its own proof in libs/spark_sat. Run both projects' proof
targets when changing the interface. Contract builds can execute the
exhaustive Boolean specification, so use small inputs for those tests.
