# KBO 가상야구 Flutter 앱

`dart_engine/`을 path 의존성으로 연결한 Flutter Android 앱입니다. 화면 6개(홈, 팀 선택, 전력 비교·예측, 경기 진행, 경기 결과, 개인 기록)와 전체 흐름을 구현했습니다. 준비 단계에서 선발·불펜·라인업을 정하고, 예측 없이 경기를 돌려볼 수도 있습니다. 디자인 기준은 저장소 루트의 `DESIGN.md`입니다.

## 실행

```powershell
cd app
flutter pub get
flutter run            # 연결된 Android 기기 또는 에뮬레이터
flutter run -d chrome  # 화면 확인용
flutter test
```

저장소 경로에 한글이 있으면 Android Gradle 빌드가 실패할 수 있습니다. Android 디버그 APK는 영문 드라이브 연결 뒤 다음처럼 빌드합니다.

```powershell
flutter build apk --debug --android-project-arg=kotlin.incremental=false
```

`flutter analyze`는 경로에 한글이 있으면 분석 서버가 비정상 종료됩니다(Flutter 3.47.9, Windows에서 확인). 영문 경로의 연결 폴더에서 실행하세요.

```powershell
New-Item -ItemType Junction -Path C:\dev\kbo -Target "<이 저장소 경로>"
cd C:\dev\kbo\app; flutter analyze
```

웹 빌드(`flutter build web`)는 연결 폴더가 아니라 원래 경로에서 하세요. 연결 폴더에서 빌드하면 `build/web/assets`에 `FontManifest.json`과 글꼴 파일이 빠져 경기천년체가 적용되지 않습니다(2026-11-19 확인). 이미 그렇게 됐으면 원래 경로에서 `flutter clean` 후 다시 빌드합니다.

## 데이터와 글꼴

- `assets/data/season_dataset.json`은 `kbo_data/kbo_2026_138278/app/season_dataset.json`의 복사본입니다. 시즌 데이터를 다시 생성했다면 이 파일도 덮어써야 합니다.
- 앱 시작 시 엔진의 `SeasonDataset.fromJson` 계약과 2026 시즌·10개 팀 검사를 통과해야 경기를 시작할 수 있습니다. 실패하면 홈의 기존 안내 영역에서 원인과 "다시 불러오기"를 보여줍니다.
- 원격 주소가 있으면 HTTPS JSON → 검증된 기기 캐시 → 포함된 JSON 순서로 읽습니다. 원격 요청은 10초 후 시간 초과 처리하며, HTTP 오류·잘못된 JSON·다른 시즌·규칙 불일치는 캐시를 덮어쓰지 않습니다. 데이터는 UTF-8로 읽습니다.
- 검증된 JSON은 `SharedPreferencesAsync`로 기기에 보관합니다(웹은 해당 브라우저 저장소). 캐시 키는 시즌·규칙·원격 주소별로 분리합니다. 캐시가 손상되거나 저장소 접근이 실패해도 포함된 JSON으로 실행할 수 있습니다. 개인 기록·중단 경기 저장과는 별개입니다.
- 원격 실패 후 캐시·포함된 기록으로 시작하면 홈의 기존 새 경기 안내 안에서 사용 중인 기록과 재시도 버튼을 표시합니다. 정상 로딩 시 기존 홈 구성을 유지합니다. 선수 소속·시즌 합계의 의미는 기존 전력 비교 하단 안내에 표시합니다. 디자인 토큰·배치·공용 컴포넌트는 변경하지 않았습니다.
- 글꼴은 경기도청 공식 배포본 경기천년체(`경기천년체_260917.zip`)의 TTF입니다. 바탕체 두 파일이 각 11~12MB라 APK가 커집니다.

## 지금 범위와 남은 일

- 예측 확정·채점(적중 +100, 무승부 0점·적중률 제외·연속 유지, 경기 ID당 1회)과 개인 기록은 기기에 저장되어 앱을 다시 켜도 남습니다. 이미 채점한 경기 ID는 재실행 후에도 다시 채점하지 않습니다.
- 진행 중인 경기는 시작할 때와 타석·교체마다 저장됩니다. 경기 화면을 나가거나 앱이 꺼져도 홈의 '중단된 경기'에서 이어할 수 있습니다. 한 번에 한 경기만 보관하며, 중단된 경기가 있을 때 새 경기를 만들면 먼저 확인합니다.
- 저장 위치: Android·데스크톱은 앱 지원 폴더의 `kbo_save/records.json`, `kbo_save/saved_game.json`(임시 파일에 쓴 뒤 교체), 웹은 브라우저 저장소(`kbo_store.records`, `kbo_store.saved_game`). 코드는 `lib/data/local_store*.dart`, `lib/state/record_book.dart`, `lib/state/saved_game.dart`입니다.
- 중단 경기는 엔진 체크포인트(seed·선발·교체·타석 수·난수 상태)를 저장하고, 이어할 때 같은 seed로 다시 진행해 되살립니다. 엔진·시즌 데이터 버전이 다르면 이어하지 않고 버리기만 제공합니다. 손상된 기록 파일은 `records.corrupt`로 보관하고 빈 기록으로 시작합니다.
- 경기 seed는 예측 확정 시 무작위로 정하고, 결과 화면에 "경기 번호"로 표시합니다.

2026-12-01 기준 Android 에뮬레이터 `Medium_Phone_API_37.0`에서 디버그 APK 설치·실행과 `kbo_save/` 폴더 생성을 확인했습니다. Android 저장소 오류를 일으키던 `jni` 의존성은 1.2.1로 고쳤습니다. 경기 전체 흐름·저장 복원·중단 경기 이어하기의 Android 확인, 실기기 확인, 릴리스 APK 서명은 6주 차 남은 작업입니다.

## 원격 데이터 설정

기본 주소는 OCI Object Storage의 공개 읽기 전용 시즌 파일입니다. `flutter run`만으로 실제 HTTPS 다운로드를 시도하고, 실패하면 검증된 기기 캐시·포함된 데이터로 이어갑니다. 기본 주소는 `lib/data/remote_config.dart`에 있습니다. OCI 키·토큰이나 별도 로그인은 필요하지 않습니다.

기본 주소: https://objectstorage.ap-osaka-1.oraclecloud.com/n/axeqzwyoa6h9/b/kbo-season-data/o/season_dataset.json

다른 제공처로 바꾸거나 원격 요청을 끄려면 다음처럼 지정합니다.

```powershell
flutter run --dart-define=KBO_DATA_URL=https://your-host.example/season_dataset.json
flutter build web --dart-define=KBO_DATA_URL=https://your-host.example/season_dataset.json
flutter run --dart-define=KBO_DATA_URL=
```

대체 주소는 예시이므로 실제 호스트로 바꿉니다. 제공 파일은 `assets/data/season_dataset.json`과 같은 계약이어야 하며 웹에서는 앱 출처에 대한 CORS 허용이 필요합니다. 기본 OCI 주소는 HTTPS 200·UTF-8·gzip·CORS 응답과 데이터 일치를 확인했습니다. Android 릴리스 manifest에 인터넷 권한을 선언했습니다.

OCI에는 gzip 파일 하나(114,333바이트)만 저장했습니다. `Content-Encoding: gzip`으로 자동 압축 해제되며 디코딩 후 950,762바이트입니다. 전용 `kbo-season-data` 버킷은 객체 다운로드만 공개하고 목록 조회·쓰기에는 인증을 요구합니다. 버전 저장·복제·자동 계층화를 켜지 않았고 새 VM·DB·상시 실행 서버를 추가하지 않았습니다. 최초 배치 절차는 `tools/deploy_oci_dataset.py`이며 기존 버킷의 공개 범위를 바꾸지 않도록 이미 존재하는 버킷에서는 중단합니다. 원본을 바꿀 때는 앱 번들과 원격 객체를 같은 검증된 데이터로 갱신해야 합니다.

## 현재 검증 (2026-12-03)

- `flutter test --no-pub`: 45개 테스트 중 44개 통과, OCI 실서버 검사 1개 건너뜀. 실서버 검사는 `flutter test --dart-define=VERIFY_OCI_REMOTE=true`로 명시해야 실행합니다.
- 엔진 회귀 검사와 사용자 지정 타순 검사를 포함한 최신 결과는 루트 [README](../README.md)와 `../outputs/week5_engine_validation_report.json`에서 확인할 수 있습니다.

## 팀 전력 보정 (2026-12-08)

- 엔진 v2.2.0을 사용합니다. 팀별 공격·수비 계수로 시뮬 팀 승률이 실제 2026 승률을 따르도록 보정했습니다.
- 계수는 `dart run tool/calibrate_team_strength.dart --iterations 15 --fit-games 150 --check-games 300 --write --report ../outputs/team_strength_calibration_report.json`(이 폴더에서, 약 13분)으로 다시 맞춥니다. 앱의 기본 선발·`BullpenPlan.suggested`·`autoPitchingChange`를 그대로 써서 앱 경기와 같은 조건으로 돌립니다.
- `flutter test`: 53개 중 52개 통과(실서버 1개 건너뜀), `dart analyze`: 지적 없음.

## 5주 차 검증 기록 (2026-11-25)

- 엔진 v2.1.0을 사용합니다. 0·1아웃 기타 아웃에서 1·2루 주자가 빈 베이스로 진루할 수 있고, 문자중계에는 '진루타'로 표시합니다(`lib/state/labels.dart`).
- `flutter test`: 33개 통과, 실서버 검사 1개 건너뜀. 새 `test/labels_test.dart`가 실제 엔진 경기에서 병살타·희생플라이·진루타 문구를 확인합니다.
- `dart analyze`: 지적 없음. `flutter build web`: 성공. 웹 빌드에서 팀 선택 → 예측 확정 → 7회까지 진행을 확인했습니다.
- 2.0.0으로 저장된 중단 경기는 엔진 버전이 달라 이어할 수 없고, 홈 카드에서 버리기만 제공합니다(4주 차 동작). 개인 기록은 유지됩니다.
- 반복 시뮬레이션·보정 결과는 `outputs/week5_validation_report.json`에 있습니다.

## 4주 차 검증 (2026-11-19)

- `flutter test`: 32개 통과, 실서버 검사 1개 건너뜀. 새 `test/persistence_test.dart`(14개)가 기록 저장·재실행 복원, 재실행 후 재채점 방지, 손상·버전 불일치 파일, 저장 실패 안내, 파일 저장소의 임시 파일 교체, 중단 경기 저장·이어하기·끝까지 같은 결과, 채점 전 꺼진 경기의 1회 채점, 새 경기 전 확인을 검사합니다.
- `flutter analyze`: 지적 없음. `flutter build web`: 성공. 웹 빌드에서 경기 도중 새로고침 → 이어하기 → 경기 종료 → 새로고침 후 기록 유지를 직접 확인했습니다.
- 엔진 v2.0.0: 41개 검사 통과(체크포인트 3개 추가). 결과는 `outputs/week4_validation_report.json`, `outputs/week4_engine_validation_report.json`.
- Android 실기기의 저장소 동작과 쓰기 도중 강제 종료는 최종 기기 검증에 남습니다.

## 3주 차 검증 (2026-11-19)

- `flutter test`: 18개 통과. 원격 다운로드·캐시 저장, 새 컨트롤러의 오프라인 복원, 잘못된 원격 데이터의 캐시 보호, 손상 캐시·HTTP 오류·시간 초과 시 번들 대체, 저장소 오류, 재시도 복구와 중복 요청 방지, 화면의 시작 제한·재시도 및 전체 경기 흐름을 검사합니다. 대체 데이터 안내의 360·768·1280 폭과 밝은·어두운 테마에서 레이아웃 오류가 없는지도 위젯 테스트로 검사합니다.
- `flutter analyze`: 지적 없음. `flutter build web`: 성공(Wasm dry run 포함).
- 엔진 v2.0.0: 38개 검사 통과. `outputs/engine_2_0_0_validation_report.json` 참조.
- 원격 장애는 HTTP 모의 응답으로 재현합니다. 실제 OCI 연결 검증은 `flutter test --dart-define=VERIFY_OCI_REMOTE=true`로 실행하며 전체 19개 테스트가 통과했습니다. 실제 `DataController`의 HTTPS 로딩·입력 계약 검사·번들과의 일치·경기 종료·통신 차단 시 다운로드 캐시 복원까지 확인합니다. 일반 `flutter test`는 실통신 검사 한 건을 건너뛰어 네트워크 없이 실행할 수 있습니다. 검증 결과는 `outputs/remote_connection_report.json`에 남겼습니다. Android 실기기의 통신·저장 확인은 최종 기기 검증에 남습니다.
