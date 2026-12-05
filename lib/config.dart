/// LiveKit sozlamalari.
///
/// Hozircha LiveKit Cloud'ning "Development token server"idan foydalanamiz
/// (faqat sinov uchun). Haqiqiy darslardan oldin o'z token serverimizga
/// o'tamiz.
/// ID GitHub'dagi LIVEKIT_TOKEN_SERVER_ID sirli o'zgaruvchisidan
/// APK yig'ilayotganda qo'yiladi (kodda saqlanmaydi).
const String kTokenServerId = String.fromEnvironment('LIVEKIT_TOKEN_SERVER_ID');

const String kTokenServerUrl =
    'https://cloud-api.livekit.io/api/v2/sandbox/connection-details';

/// O'qituvchi shu nom bilan boshlanadigan identity bilan kiradi.
const String kTeacherIdentityPrefix = 'oqituvchi';
