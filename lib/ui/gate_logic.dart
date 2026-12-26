/// Keputusan gerbang keras di dalam cabang aplikasi.
///
/// Urutan ini cermin Kotlin: ban mengalahkan masuk-ulang, lalu
/// maintenance, lalu update, terakhir shell. Di luar cabang aplikasi
/// (splash/onboarding/login) keputusan ini tidak dipakai sama sekali.
enum GerbangAplikasi { ban, masukUlang, maintenance, update, shell }

GerbangAplikasi pilihGerbangAplikasi({
  required bool banned,
  required bool perluMasukUlang,
  required bool maintenance,
  required bool adaUpdate,
}) {
  if (banned) return GerbangAplikasi.ban;
  if (perluMasukUlang) return GerbangAplikasi.masukUlang;
  if (maintenance) return GerbangAplikasi.maintenance;
  if (adaUpdate) return GerbangAplikasi.update;
  return GerbangAplikasi.shell;
}
