from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import xml.etree.ElementTree as E


out = Path(__file__).resolve().parent
ref = out / 'KBO_4주차_활동보고서.docx'
final = out / 'KBO_5주차_활동보고서.docx'
ns = {'w': 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}

with ZipFile(ref) as archive:
    parts = {name: archive.read(name) for name in archive.namelist()}
baseline = dict(parts)
doc = E.fromstring(parts['word/document.xml'])
body = doc.find('w:body', ns)
paragraphs = body.findall('w:p', ns)

# Keep the established two-page report layout and replace only its text slots.
content = {
    0: ['5주차 활동 보고서'],
    1: ['KBO 시즌 기록 기반 가상야구 및 승부 예측 앱'],
    2: ['활동 주제  ', '반복 시뮬레이션·확률 보정과 경기 운영 화면 보강'],
    3: ['활동 구분  ', '6주 개발 계획 중 5주차'],
    4: ['1 활동 목표와 결과'],
    5: ['서로 다른 seed로 가상 경기를 반복 실행하여 경기 엔진의 확률 편향을 점검하고, 실제 2026 KBO 리그의 득점·사건 분포와 비교하였다. 반복 도구의 seed 편향을 수정하고 엔진 2.1.0에 아웃 때 진루를 반영하였다. 2026년 11월 25일 핵심 검증에서는 엔진 48개와 Flutter 33개 테스트가 통과했으며 실서버 OCI 검사 1개는 건너뛰었다.'],
    6: ['2 주요 활동 내용'],
    7: ['반복 시뮬레이션과 seed 개선  ', 'KT 원정–삼성 홈 고정 대진 2,000경기와 10개 팀의 90개 순서 대진×200경기, 총 18,000경기를 실행하였다. 연속된 작은 seed가 첫 추첨을 치우치게 하고 대진마다 같은 seed 목록을 재사용하면 표본이 줄어드는 문제를 확인하여, 앱과 같은 dart:math Random 방식으로 경기별 서로 다른 seed를 뽑도록 spreadSeeds를 수정하였다.'],
    8: ['리그 비교와 원인 분석  ', '전체 시뮬레이션에서 팀당 득점은 4.21점으로 실제 5.07점보다 낮았고, 무승부는 3.46%로 실제 2.36%보다 높았다. 타율은 .2585 대 .2680, 팀·경기당 타석은 38.96 대 39.40이었다. 팀별 경기당 득점 상관은 0.931이지만 승률 폭은 실제보다 좁았다. 선발을 오래 쓰고 주전 9명만 사용하며 도루·실책·폭투·불펜 깊이를 모델링하지 않는 구조가 원인으로 분석되었다.'],
    9: ['엔진 2.1.0 보정  ', '새 사건을 추가해 실제 득점에 맞추지 않고, 0·1아웃 기타 아웃에서 병살이 아닌 경우 빈 베이스가 있으면 2루 주자는 35%, 1루 주자는 20% 확률로 한 베이스 진루하도록 하였다. 로그에는 runner_advanced_on_out, 화면에는 진루타로 표시한다. 두 확률을 0으로 두면 2.0.0 예제를 그대로 재현하도록 호환성 검사를 추가하였다.'],
    10: ['화면과 경기 운영 보강  ', '11월 26일 팀 엠블럼·선발 얼굴 사진, 필승조·추격조·마무리 기반 자동 불펜, 예측 없이 돌려보기와 웹 저장 포트 고정을 추가하였다. 데이터 실패 시 대체 데이터·다시 불러오기 안내를 유지하고, 화면과 저장 형식은 기존 기록을 읽을 수 있도록 넓혔다.'],
    12: ['3 검증 결과와 산출물'],
    13: ['저장된 week5_validation_report.json 기준으로 엔진 테스트 48개와 Flutter 테스트 33개가 모두 통과하고 실패는 없었다. OCI 실서버 검사는 기본 실행에서 1개 건너뛰었으며, dart analyze는 엔진·앱 모두 지적 없음, Flutter 웹 빌드도 성공하였다. 이후 사용자 지정 타순 검사가 추가된 최신 엔진 회귀 보고서는 50개 통과 기준으로 갱신되었다.'],
    14: ['고정 대진 결과: 2,000경기에서 KT의 무승부 제외 승률은 51.14%(95% Wilson 구간 48.91~53.36%), 무승부 3.2%, 팀당 평균 득점 4.46점, 연장 비율 9.75%였다. 18,000경기에서는 8종 타석 사건 비율이 엔진 입력 확률과 0.1%p 안에서 일치했고, 병살타/타석은 1.89%로 실제 1.84%에 가까웠다.'],
    15: ['보정 민감도  ', '2루→3루 확률 0.25~0.45, 1루→2루 확률 0.10~0.30의 9개 조합을 같은 seed로 비교하였다. 팀당 득점은 4.20~4.32점 범위에 머물렀고, 리그 평균 입력 기준선은 9이닝 4.42점에서 4.55점으로 상승했다. 따라서 선택한 중간값은 실제 합계에 맞춘 과적합이 아니라 누락된 진루를 제한적으로 반영한 근사치로 기록하였다.'],
    16: ['주요 산출물  ', 'dart_engine/bin/batch_simulate.dart와 calibrate.dart, week5_validation_report.json, week5_simulation_report.json, week5_calibration_report.json, week5_engine_validation_report.json, engine_2_1_0_example_game.json, 엔진 2.1.0과 화면·저장·불펜 보강 코드.'],
    17: ['4 문제점과 처리 내용'],
    18: ['반복 도구의 seed 선택은 결과를 왜곡할 수 있어 독립 seed 생성과 1,000경기 유효성 회귀 검사를 추가하였다. 앱은 원래 경기마다 균등한 seed를 선택하므로 앱 실행에는 영향이 없었다. 엔진 데이터 버전은 바꾸지 않아 OCI 시즌 JSON을 다시 배포할 필요도 없었다.'],
    19: ['시뮬레이션 득점은 실제보다 약 17% 낮고 무승부 비율은 높으며 홈 이점과 불펜·도루·실책·폭투는 아직 반영하지 않는다. 팀 간 승률도 실제 순위보다 압축되어 있으므로 결과는 실제 경기 예측이 아니다. 2.0.0에서 저장한 중단 경기는 2.1.0으로 이어할 수 없어 홈에서 버리기만 제공하고, 기존 개인 기록은 유지한다.'],
    20: ['5 활동 정리와 다음 계획'],
    21: ['반복 검증으로 엔진의 seed 편향을 제거하고 실제 리그와의 차이를 수치로 확인한 뒤, 진루타만 제한적으로 추가하여 엔진 2.1.0을 확정하였다. 화면에는 팀·선발 정보와 불펜 운용, 예측 없이 돌려보기를 연결하였다. 다음 6주차에는 Android 전체 흐름과 저장·복구, 릴리스 APK와 제출 자료를 최종 확인한다.'],
    22: ['작성 근거: week5_validation_report.json, week5_simulation_report.json, week5_calibration_report.json, week5_engine_validation_report.json 및 2026-11-26 화면 변경 기록. 핵심 수치는 2026-11-25 저장 검증 결과이며, 최신 엔진 50개 수치는 이후 회귀 보고서에 추가된 검사까지 구분해 기록하였다.'],
}

for index, values in content.items():
    runs = paragraphs[index].findall('w:r', ns)
    assert len(runs) == len(values), (index, len(runs), len(values))
    for run, text in zip(runs, values):
        text_node = run.find('w:t', ns)
        assert text_node is not None
        text_node.text = text

parts['word/document.xml'] = E.tostring(doc, encoding='UTF-8', xml_declaration=True)
for name in ['word/footer1.xml', 'docProps/core.xml']:
    if name in parts:
        parts[name] = (
            parts[name]
            .decode('utf8')
            .replace('4주차', '5주차')
            .replace('개인 기록 저장과 중단 경기 복구 구현', '반복 시뮬레이션·확률 보정과 경기 운영 화면 보강')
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
assert ''.join(paragraphs[0].itertext()) == '5주차 활동 보고서'
print('Created and checked:', final)
