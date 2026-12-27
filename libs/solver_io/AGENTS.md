# solver_io

Keep process handling, serialization and producer code outside SPARK.
Pass only typed evidence to the validators in spark_sat, spark_smt and
spark-bmc. A producer must never write directly to the client stdout.
Exercise rejected and interrupted runs as well as accepted certificates.
