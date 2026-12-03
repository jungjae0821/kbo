from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from lxml import etree as E
import hashlib, json

out = Path(__file__).resolve().parent
qa = out / '.week4-qa'
qa.mkdir(exist_ok=True)
ref = out / 'KBO_3주차_활동보고서.docx'
final = out / 'KBO_4주차_활동보고서.docx'
ns = {'w': 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
with ZipFile(ref) as z:
    parts = {n: z.read(n) for n in z.namelist()}
baseline = dict(parts)
doc = E.fromstring(parts['word/document.xml'])
ps = doc.find('w:body', ns).findall('w:p', ns)
content = {
0: ['4주차 활동 보고서'],
1: ['KBO 시즌 기록 기반 가상야구 및 승부 예측 앱'],
2: ['활동 주제  ', '개인 기록 저장과 중단 경기 복구 구현'],
3: ['활동 구분  ', '6주 개발 계획 중 4주차'],
4: ['1 활동 목표와 결과'],
5: ['앱을 종료한 뒤 다시 실행해도 개인 기록과 중단된 경기를 복원하도록 구현하였다. 3주차에 선행 구현한 예측 확정·채점을 기기 저장과 연결하고, 재실행 후에도 같은 경기의 점수가 중복 지급되지 않도록 하였다. 4주차 저장 검증 결과는 Flutter 32개, 엔진 41개 검사 통과이다.'],
6: ['2 주요 활동 내용'],
7: ['기기 저장소 구성  ', 'Android·데스크톱은 앱 지원 폴더의 kbo_save/에 JSON 파일을 저장하고, 웹은 브라우저 저장소를 사용하도록 분리하였다. 임시 파일에 쓴 뒤 기존 파일과 교체하고 쓰기를 순서대로 처리하여 저장 요청이 겹치는 경우에 대비하였다. 시즌 데이터 캐시와 개인 기록 저장은 별도로 관리하였다.'],
8: ['개인 기록 저장과 복원  ', '누적 점수, 예측 횟수, 승패 결정 경기 수, 적중 수, 현재·최다 연속 적중과 최근 경기 기록을 저장하였다. 기록 형식 v1과 경기별 엔진·데이터 버전을 포함하고, 읽을 때 경기 ID 중복을 제거하며 연속 적중을 다시 계산하도록 하였다. 재실행 후에도 이미 채점한 경기는 다시 채점하지 않는다.'],
9: ['경기 체크포인트 구현  ', '엔진에 toCheckpoint()와 GameEngine.restore()를 추가하였다. seed, 선발투수, 교체 내역과 타석 수를 저장하고 같은 과정을 재실행하여 상태를 복구한다. 난수 상태와 경기 상태의 일치를 검사하며 엔진·데이터 버전 불일치나 변조된 상태는 거부하도록 하였다.'],
10: ['중단 경기와 화면 연결  ', '예측 팀과 체크포인트를 경기 시작·매 타석·선수 교체 때 저장하였다. 홈에 점수·이닝·예측과 이어하기·버리기를 표시하고, 새 경기 시작 전 기존 경기 폐기를 확인하도록 하였다. 결과 기록 저장이 끝난 뒤 중단 경기 파일을 삭제하여 미채점 경기가 유실되지 않도록 하였다.'],
12: ['3 검증 결과와 산출물'],
13: ['2026년 11월 19일 저장된 검증 보고서에서 Flutter 테스트 32개와 엔진 v2.0.0 검사 41개가 통과하고 실패는 없었다. Flutter 저장·복구 테스트 14개를 추가했으며, 실제 OCI 연결 검사 1개는 이번 주에 재실행하지 않아 건너뛰었다. 정적 분석은 지적 사항이 없었고 웹 빌드도 성공하였다.'],
14: ['웹 앱에서 2회까지 진행한 뒤 새로고침하고 같은 상태로 이어하기를 확인하였다. 이후 경기를 끝내고 다시 새로고침했을 때 기록은 1경기로 유지되고 중단 경기는 남지 않았다. 엔진 검사는 경기 도중·시작·종료 상태 복원, 복원 후 동일한 최종 결과, 버전 불일치·변조 거부를 확인하였다.'],
15: ['예외 상황 검증  ', '손상 기록 보관과 초기화, 지원하지 않는 저장 형식 거부, 기록 로딩 전 완료 경기 병합, 저장 실패 안내를 검사하였다. 종료했지만 미채점인 경기는 이어할 때 한 번만 채점하고, 같은 저장본을 다시 복원해도 점수가 늘지 않음을 확인하였다. 파일 교체는 Windows 파일 시스템에서 검사하였다.'],
16: ['주요 산출물  ', 'local_store*.dart(저장소), record_book.dart(개인 기록), saved_game.dart(중단 경기), game.dart(체크포인트), 저장·복구 화면, persistence_test.dart, week4_validation_report.json, week4_engine_validation_report.json.'],
17: ['4 문제점과 처리 내용'],
18: ['손상된 개인 기록은 records.corrupt로 보관하고 안내와 함께 새 기록을 시작하도록 하였다. 저장 실패 시 기록을 메모리에 유지하고 홈에서 안내한다. 호환되지 않는 중단 경기는 이어하기를 막고 버리기만 제공하여 잘못된 상태로 경기를 재개하지 않도록 하였다.'],
19: ['Android 실기기의 저장소 동작과 파일 쓰기 중 강제 종료는 4주차에 검증하지 못해 6주차 기기 검증 대상으로 남겼다. 복구는 타석을 재실행하는 방식이므로 경기 길이에 따라 처리량이 늘어난다. 별도 환경설정 화면이 없어 저장할 설정 항목은 아직 없다.'],
20: ['5 활동 정리와 다음 계획'],
21: ['앱 재실행 후에도 개인 기록과 중단 경기를 이어가고 같은 경기의 중복 채점을 막는 저장·복구 흐름을 완성하였다. 다음 5주차에는 서로 다른 seed로 1,000회 이상 반복 시뮬레이션하고 실제 리그의 득점·사건 분포와 비교하여 확률 편향을 점검·보정할 계획이다.'],
22: ['작성 근거: 수정된 README의 4주차 진행 기록, week4_validation_report.json과 week4_engine_validation_report.json(2026-11-19). 수치는 당시 저장 기록이며 이번 작성 중 앱 검사를 재실행한 결과는 아니다. 주차는 개발 단계이며 날짜는 README의 커밋 기준이다.'],
}

# The retained reference controls typography, geometry, paragraph slots and runs.
contract = {
    'reference': str(ref), 'sha256': hashlib.sha256(ref.read_bytes()).hexdigest(),
    'sections': len(doc.findall('.//w:sectPr', ns)),
    'page_geometry': [E.tostring(x).decode() for x in doc.findall('.//w:sectPr', ns)],
    'slots': {str(i): {'runs': len(ps[i].findall('w:r', ns)), 'role': vals[0][:50]} for i, vals in content.items()},
    'preserve': 'All package parts except document.xml, footer1.xml, core.xml. Preserve paragraph/run formatting and p[11] page break; two-page source structure.',
    'render_limitation': 'Bundled renderer attempted; soffice.exe unavailable. Actual Word pagination remains unverified.',
    'part_inventory': {n: hashlib.sha256(b).hexdigest() for n, b in parts.items()},
}
(qa / 'artifact.md').write_text('# 4주차 보고서 양식 계약\n\n' + json.dumps(contract, ensure_ascii=False, indent=2), encoding='utf8')
for i, vals in content.items():
    runs = ps[i].findall('w:r', ns)
    assert len(runs) == len(vals), (i, len(runs), len(vals))
    for run, text in zip(runs, vals):
        run.find('w:t', ns).text = text
parts['word/document.xml'] = E.tostring(doc, encoding='UTF-8', xml_declaration=True, standalone=True)
for name in ['word/footer1.xml', 'docProps/core.xml']:
    if name in parts:
        parts[name] = parts[name].decode('utf8').replace('3주차', '4주차').replace('Flutter 화면 구현과 Dart 경기 엔진 연결', '개인 기록 저장과 중단 경기 복구 구현').encode('utf8')
with ZipFile(final, 'w', ZIP_DEFLATED) as z:
    for name, data in parts.items():
        z.writestr(name, data)

with ZipFile(final) as z:
    assert z.testzip() is None
    for name in z.namelist():
        if name.endswith('.xml'):
            E.fromstring(z.read(name))
        if name not in ['word/document.xml', 'word/footer1.xml', 'docProps/core.xml']:
            assert z.read(name) == baseline[name], name
assert hashlib.sha256(ref.read_bytes()).hexdigest() == contract['sha256']
assert len(doc.findall('.//w:br[@w:type="page"]', ns)) == 1
assert ''.join(ps[0].itertext()) == '4주차 활동 보고서'
print('Created and checked:', final)
