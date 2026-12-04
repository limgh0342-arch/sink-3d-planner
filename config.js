// 서버(Supabase) 연결 설정
// 비워 두면 "체험 모드"로 동작합니다: 로그인 없이 이 기기(브라우저)에만 저장됩니다.
// Supabase 프로젝트를 만든 뒤 Project Settings → API 에 있는
//   Project URL  → supabaseUrl
//   anon public key (또는 publishable key) → supabaseAnonKey
// 를 붙여 넣으면 업체 로그인과 서버 저장이 켜집니다. (이 두 값은 공개되어도 되는 값입니다)
window.SINK3D_CONFIG = {
  supabaseUrl: "",
  supabaseAnonKey: ""
};
