from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import xml.etree.ElementTree as E


out = Path(__file__).resolve().parent
ref = out / 'KBO_5주차_활동보고서.docx'
final = out / 'KBO_6주차_활동보고서.docx'
ns = {'w': 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}

with ZipFile(ref) as archive:
    parts = {name: archive.read(name) for name in archive.namelist()}
baseline = dict(parts)
doc = E.fromstring(parts['word/document.xml'])
body = doc.find('w:body', ns)
paragraphs = body.findall('w:p', ns)

# Keep the established two-page report layout and replace only its text slots.
content = {
    0: ['6주차 활동 보고서'],
    1: ['KBO 시즌 기록 기반 가상야구 및 승부 예측 앱'],
    2: ['활동 주제  ', 'Android 최종 검증, 기록 규칙 대조, 팀 전력 보정과 릴리스 APK 배포'],
    3: ['활동 구분  ', '6주 개발 계획 중 6주차(최종)'],
    4: ['1 활동 목표와 결과'],
    5: ['Android 에뮬레이터와 실기기에서 앱 전체 흐름과 저장·복구를 확인하고, 경기 기록 계산을 실제 야구 규칙과 대조하여 고쳤다. 사용 안내·시연 자료를 갖추고 앱 이름과 아이콘을 정리한 뒤 릴리스 APK를 GitHub Releases에 배포하였다. 마지막으로 팀별 공격·수비 계수(엔진 2.2.0)를 더해 시뮬레이션 팀 승률을 실제 2026 성적에 맞췄다. 최종 검증에서 Flutter 테스트 52개와 엔진 회귀 검사 53개가 통과하였다.'],
    6: ['2 주요 활동 내용'],
    7: ['Android 실행과 저장소 오류 수정  ', 'Android Studio와 에뮬레이터(API 37)를 구성하고 디버그 APK를 설치·실행하였다. Android에서만 개인 기록과 중단 경기를 읽지 못하는 문제가 있었는데, path_provider가 쓰는 jni 1.2.0(회수 버전)이 Context 클래스를 찾지 못한 것이 원인이었다. jni를 1.2.1로 올려 해결하였다. 한글 경로 빌드 거부는 subst 드라이브 연결로 우회하였다.'],
    8: ['경기 운영과 화면 개선  ', '선발이 잘 던지면 완투하고 많이 맞으면 조기 강판하도록 투수 운용을 바꾸고, 불펜을 필승조·추격조·마무리 역할로 나누었다. 1,200팀-경기 시뮬레이션에서 선발 평균 6.4이닝, 경기당 구원 1.8명이었다. 라인업 드래그와 수비 위치 교환, 추정 투구수·당일 타격 표시, 한 타석씩 돌려보기를 넣고, 문자중계는 득점·아웃·출루를 색으로 구분하였다.'],
    9: ['야구 기록 규칙 대조  ', '엔진의 진루·아웃·이닝·종료 규칙은 공식 야구 규칙과 일치하였다. 끝내기 안타 인정 루타, 진 팀 홀드, 4사구 집계, 공동 순위를 실제 규칙대로 고쳤다. 또 시뮬 팀 승률 폭이 44~54%로 좁아 엔진 2.2.0에서 팀별 공격·수비 계수를 앱과 같은 조건의 반복 시뮬레이션으로 맞췄고, 27,000경기 검증에서 실제 승률과 평균 0.7%p, 최대 2.3%p 차이(상관 0.994)가 되었다.'],
    10: ['사용 안내와 배포 준비  ', '앱 안 사용 안내 화면(게임 방법·채점·규칙·저장·데이터 출처)과 앱 삭제 시 기록 사라짐 안내, 사용 안내·시연 자료 문서를 작성하였다. 앱 이름을 KBO 가상야구로, 아이콘을 남색 바탕 야구공으로 바꾸고 릴리스 APK(약 56.5MB)를 GitHub Releases에 올렸다. 처음 v0.1.1을 올린 뒤 팀 전력 보정을 넣은 v0.1.2로 바꿨다.'],
    12: ['3 검증 결과와 산출물'],
    13: ['2026년 12월 10일 다시 확인한 결과 Flutter 테스트 53개 중 52개가 통과하고 실서버 OCI 검사 1개는 건너뛰었으며, 엔진 회귀 검사 53개가 모두 통과하였다. dart analyze는 앱·엔진 모두 지적 없음, 릴리스 빌드도 성공하였다. 에뮬레이터에서 준비 → 예측 경기·돌려보기 → 결과·상세 기록 → 개인 기록, 앱 강제 종료 후 이어하기까지 확인했고, 릴리스 APK(v0.1.1)는 실기기에 설치하여 실행을 확인하였다.'],
    14: ['배포 점검: 앱과 엔진 코드에는 API 키·토큰·OCI 인증 정보가 없고, 수집 도구는 환경변수로만 키를 읽는다. 앱에 넣은 시즌 JSON은 OCI에 배포된 파일과 내용이 같으며, 엔진 패키지 버전을 실제 엔진 버전(현재 2.2.0)에 맞췄다. 데이터 제공처의 이용·재배포 조건과 앱 안 출처 표기도 확인하였다.'],
    15: ['남은 한계  ', '정식 배포 키가 없어 릴리스 APK는 디버그 키로 서명했으므로 설치 시 출처를 알 수 없는 앱 허용이 필요하다. v0.1.2 APK의 기기 설치는 아직 확인하지 않았다. 팀당 득점은 실제보다 약 13% 낮고 도루·실책·폭투는 다루지 않으며, 팀 계수는 시즌 평균 전력이라 데이터가 바뀌면 다시 맞춰야 한다.'],
    16: ['주요 산출물  ', '릴리스 APK(GitHub Releases v0.1.2), 소스 코드, docs/user_guide.md, docs/demo_script.md, 앱 안 사용 안내 화면, 팀 전력 보정 보고서, 1~6주차 활동보고서와 주차별 검증 보고서.'],
    17: ['4 문제점과 처리 내용'],
    18: ['Android에서만 기기 저장소 경로를 얻지 못하는 문제는 웹 테스트로는 드러나지 않았다. 에뮬레이터 로그에서 ClassNotFoundException을 확인해 의존성 버전 문제로 좁혔고, 수정 후 저장 폴더 생성과 안내 문구 사라짐을 확인하였다.'],
    19: ['희생플라이는 엔진의 득점 아웃을 모두 희생플라이로 세므로 리그 합계는 맞지만 개별 땅볼 타점은 구분하지 않는다. 시뮬레이션 결과는 실제 경기 예측이 아니라 시즌 기록을 입력으로 한 가상 경기임을 앱과 문서에 안내하였다.'],
    20: ['5 활동 정리와 다음 계획'],
    21: ['6주 계획에 따라 데이터 준비, Dart 경기 엔진, Flutter 화면, 기록 저장·복구, 반복 시뮬레이션·보정을 거쳐 Android 최종 검증과 배포까지 마쳤다. 사용자는 GitHub Releases에서 APK를 받아 팀 선택부터 예측, 가상 경기, 채점, 개인 기록까지 앱에서 이용할 수 있다. 이후에는 정식 배포 키 서명과 도루·실책 등 남은 경기 요소 반영을 검토한다.'],
    22: ['작성 근거: README 6주 차 기록, 2026-12-04 에뮬레이터 점검, 2026-12-08 테스트·정적 분석·릴리스 빌드 결과와 GitHub Releases v0.1.1·v0.1.2, 팀 전력 보정 보고서, 2026-12-10 재검증. 실기기 실행과 데이터 이용 조건은 개발자가 직접 확인한 결과이다.'],
}

for index, values in content.items():
    runs = paragraphs[index].findall('w:r', ns)
    assert len(runs) == len(values), (index, len(runs), len(values))
    for run, text in zip(runs, values):
        text_node = run.find('w:t', ns)
        assert text_node is not None
        assert '@@' not in text, (index, text)
        text_node.text = text

parts['word/document.xml'] = E.tostring(doc, encoding='UTF-8', xml_declaration=True)
for name in ['word/footer1.xml', 'docProps/core.xml']:
    if name in parts:
        parts[name] = (
            parts[name]
            .decode('utf8')
            .replace('5주차', '6주차')
            .replace('반복 시뮬레이션·확률 보정과 경기 운영 화면 보강', 'Android 최종 검증, 기록 규칙 대조, 팀 전력 보정과 릴리스 APK 배포')
            .encode('utf8')
        )

with ZipFile(final, 'w', ZIP_DEFLATED) as archive:
    for name, data in parts.items():
        archive.writestr(name, data)

# Validate the package and prove that the template's non-text parts were retained.
with ZipFile(final) as archive:
    assert archive.testzip() is None
    for name in archive.namelist():
        if name.endswith('.xml'):
            E.fromstring(archive.read(name))
        if name not in ['word/document.xml', 'word/footer1.xml', 'docProps/core.xml']:
            assert archive.read(name) == baseline[name], name

assert len(doc.findall('.//w:br[@w:type="page"]', ns)) == 1
assert ''.join(paragraphs[0].itertext()) == '6주차 활동 보고서'
print('Created and checked:', final)
