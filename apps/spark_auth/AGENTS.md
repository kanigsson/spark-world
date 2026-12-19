# spark_auth

Treat the verifier protocol, both Unix listeners and the Caddy snippet as one
interface. Run the two-site tests after changes to any of them. Never run the
fixture against a real account file. Keep HTTP framing, OS calls and libsodium
outside the proof in src/. All decisions and state transitions in core/ must
pass both flow and functional proof with the pinned prover. Do not add a
success path in error handling. Keep deployment and recovery in README.md.

Auth_Inputs.Same is the one SPARK_Mode => Off body in core/. Its fixed-size
comparison calls sodium_memcmp and assumes its equality contract. The test
clock is linked into a separate executable. Keep it out of the bundle.
