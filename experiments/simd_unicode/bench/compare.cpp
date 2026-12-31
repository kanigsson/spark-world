#include <simdutf.h>
#include <unicode/ustring.h>
#include <algorithm>
#include <array>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

extern "C" {
int spark_valid(const char *, int);
int spark_sse_valid(const char *, int);
int portable_valid(const char *, int);
int spark_decode(const char *, int, char16_t *);
int spark_encode(const char16_t *, int, char *);
}
size_t u8u16(char **, size_t *, char **, size_t *);

static void require(bool condition, const char *name) {
  if (!condition) {
    std::fprintf(stderr, "Incorrect result from %s\n", name);
    std::abort();
  }
}

template<class F>
static void measure(const char *corpus, const char *op, const char *name,
                    size_t bytes, F call) {
  constexpr int repetitions = 256;
  std::array<double, 7> times;
  using clock = std::chrono::steady_clock;
  volatile size_t sink = 0;
  for (auto &time : times) {
    auto start = clock::now();
    for (int i = 0; i < repetitions; ++i)
      sink = call();
    time = std::chrono::duration<double>(clock::now() - start).count();
  }
  require(sink != 0, name);
  std::sort(times.begin(), times.end());
  std::printf("%s,%s,%s,%zu,%.3f\n", corpus, op, name, bytes,
              bytes * repetitions / 1073741824.0 / times[times.size()/2]);
}

static void run(const char *label, const char *phrase) {
  std::string text;
  while (text.size() < 65536)
    text += phrase;
  int n = int(text.size());
  // Leave guard space for the old u8u16 implementation. No padding is
  // included in the input length or advertised capacity.
  text.resize(n + 64);
  auto src = text.data();
  std::vector<char16_t> reference(n), wide(n + 32);
  std::vector<char> narrow(3 * n);
  int m = int(simdutf::convert_utf8_to_utf16le(src, n, reference.data()));
  require(m > 0, "reference");
  auto dst = wide.data();
  auto utf16 = reference.data();
  auto out = narrow.data();

  auto validate = [&](const char *name, auto f) {
    require(f(), name);
    measure(label, "validate", name, n, f);
  };
  auto decode = [&](const char *name, auto f) {
    std::fill(wide.begin(), wide.end(), 0xffff);
    require(int(f()) == m && std::equal(utf16, utf16 + m, dst), name);
    measure(label, "decode", name, n, f);
  };
  auto encode = [&](const char *name, auto f) {
    std::fill(narrow.begin(), narrow.end(), 0);
    require(int(f()) == n && std::equal(src, src + n, out), name);
    measure(label, "encode", name, 2 * m, f);
  };

  validate("fast_strings", [&] { return spark_valid(src, n); });
  if (__builtin_cpu_supports("sse4.1") && __builtin_cpu_supports("ssse3"))
    validate("SSE", [&] { return spark_sse_valid(src, n); });
  validate("portable", [&] { return portable_valid(src, n); });
  decode("fast_strings", [&] { return spark_decode(src, n, dst); });
  encode("fast_strings", [&] { return spark_encode(utf16, m, out); });
  for (auto impl : simdutf::get_available_implementations()) {
    if (!impl->supported_by_runtime_system())
      continue;
    std::string name(impl->name());
    validate(name.c_str(), [&] { return impl->validate_utf8(src, n); });
    decode(name.c_str(), [&] { return impl->convert_utf8_to_utf16le(src, n, dst); });
    encode(name.c_str(), [&] { return impl->convert_utf16le_to_utf8(utf16, m, out); });
  }
  decode("ICU", [&] {
    UErrorCode status = U_ZERO_ERROR;
    int32_t length = 0;
    u_strFromUTF8(dst, n, &length, src, n, &status);
    return U_SUCCESS(status) ? length : 0;
  });
  encode("ICU", [&] {
    UErrorCode status = U_ZERO_ERROR;
    int32_t length = 0;
    u_strToUTF8(out, 3*m, &length, utf16, m, &status);
    return U_SUCCESS(status) ? length : 0;
  });
  decode("u8u16", [&] {
    char *in = src, *p = reinterpret_cast<char *>(dst);
    size_t left = n, space = 2*n;
    auto rc = u8u16(&in, &left, &p, &space);
    return rc == size_t(-1) || left ? 0 : n - space/2;
  });
}

extern "C" void run_comparisons() {
  std::fprintf(stderr, "simdutf %s, ICU %s\n", SIMDUTF_VERSION, U_ICU_VERSION);
  std::puts("corpus,operation,implementation,input_bytes,GiB_per_s");
  run("ASCII", "Running the Unicode benchmark on a warm buffer. 1234567890\n");
  run("Arabic", u8"في الصباح خرجنا إلى الحديقة، وكانت الطيور تغني فوق الأشجار. ");
  run("Chinese", u8"清晨的阳光穿过树林，远处的河水缓缓流向大海。");
  run("Japanese", u8"駅から公園まで歩いて、川の近くで昼ご飯を食べました。2026年。");
  run("Korean", u8"오늘 아침에는 날씨가 좋아서 강을 따라 천천히 걸었습니다. ");
  run("Mixed", u8"Résumé 42 — Καλημέρα κόσμε! مرحبا 世界 🌍 / 東京 / 서울.\n");
  run("Emoji", u8"🌍🚀🐈🦊🎉😀🐿🍎");
}
