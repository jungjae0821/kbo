from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from lxml import etree as E
import hashlib, json, html, re
root=Path.cwd(); out=root/'outputs'; qa=out/'.week3-qa'; qa.mkdir(exist_ok=True)
ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
ref=out/'KBO_2주차_활동보고서.docx'
with ZipFile(ref) as z:
    parts={n:z.read(n) for n in z.namelist()}
doc=E.fromstring(parts['word/document.xml']); ps=doc.find('w:body',ns).findall('w:p',ns)
content={
0:['3주차 활동 보고서'],
1:['KBO 시즌 기록 기반 가상야구 및 승부 예측 앱'],
2:['활동 주제  ','Flutter 화면 구현과 Dart 경기 엔진 연결'],
3:['활동 구분  ','6주 개발 계획 중 3주차'],
4:['1 활동 목표와 결과'],
5:['2주차에 구현한 Dart 경기 엔진을 Flutter 앱에 연결하여 팀 선택부터 경기 결과 확인까지 진행할 수 있도록 하였다. 시즌 데이터 로딩과 6개 화면을 구현하고, 예측 확정·채점·실행 중 중복 채점 방지도 앞당겨 완성하였다. 3주차 저장 검증 결과는 Flutter 19개, 엔진 38개 검사 통과이다.'],
6:['2 주요 활동 내용'],
7:['Flutter 화면과 이동 흐름  ','홈, 팀 선택, 전력 비교·예측, 경기 진행, 경기 결과, 개인 기록을 구현하였다. 홈에 예측 점수판과 정규시즌 순위를 표시하고, 같은 팀끼리의 대결을 막았다. 전력·선발·타순을 확인하고 양 팀 선발투수를 변경할 수 있도록 연결하였다.'],
8:['예측 확정과 경기 진행  ','승리 팀을 고른 뒤 확인 대화상자에서 확정하면 경기를 시작하도록 하였다. 화면에서 다음 타석 또는 다음 내 팀 수비까지 진행하고, 점수·이닝·아웃·주자와 문자중계를 엔진 상태에 맞춰 갱신하였다. 예측한 팀의 투수 교체와 대타도 연결하였다.'],
9:['원격 데이터와 오류 대응  ','OCI HTTPS에서 시즌 JSON을 읽고 구조·규칙·시즌을 검사한 뒤 적용하였다. 연결이 실패하면 검증된 기기 캐시, 앱에 포함한 JSON 순서로 대체하였다. 로딩·실패·재시도를 표시하고 데이터 준비 전에는 경기를 시작하지 못하게 하였다.'],
10:['경기 규칙과 채점 연결  ','엔진 v2.0.0에서 사구를 포함한 8종 결과, 최대 11회, 추가 진루·병살·득점 아웃을 반영하였다. 적중 시 100점, 빗나감·무승부는 0점으로 처리하고 무승부는 적중률 분모에서 제외하였다. 경기 ID로 실행 중 중복 채점을 막았다.'],
12:['3 검증 결과와 산출물'],
13:['2026년 11월 19일 저장된 검증 보고서에서 Flutter 테스트 19개와 엔진 v2.0.0 검사 38개가 모두 통과하였다. Flutter 정적 분석은 지적 사항이 없었으며 웹 빌드와 Wasm 사전 검사도 성공하였다. 수치는 당시 저장 기록이며 보고서 작성 중 앱 검사를 새로 실행한 결과는 아니다.'],
14:['실제 OCI 연결 검사에서는 번들 대체를 끈 상태로 HTTPS JSON을 받아 팀 10개·선수 591명을 확인하고, 다운로드한 데이터로 경기를 끝까지 진행하였다. 별도 실패 경로 검사에서는 손상 JSON·다른 시즌·규칙 불일치를 거부하고, 정상 캐시를 보존하며 재시도로 복구하는 동작을 확인하였다.'],
15:['화면 검증  ','팀 선택·선발 변경·예측 확정·교체·경기 종료·단일 채점 흐름을 검사하였다. 대체 데이터 안내는 폭 360·768·1280과 라이트·다크 조건에서 확인하였다. 이는 당시 위젯 검사 범위이며 Android 실기기 검증을 대신하지 않는다.'],
16:['주요 산출물  ','Flutter 앱(app/), 화면과 연결한 Dart 엔진, week3_validation_report.json, remote_connection_report.json, engine_2_0_0_validation_report.json, 데이터 명세와 화면 구성안.'],
17:['4 문제점과 처리 내용'],
18:['네트워크 오류가 발생해도 가상 경기를 이용할 수 있도록 캐시·번들 대체와 재시도를 마련하였다. 데이터 계약을 검사한 후에만 정상 캐시를 교체하고, 캐시 저장이 불가능해도 검증된 데이터를 메모리에서 사용하도록 처리하였다. 선수 소속과 시즌 합계 해석에 관한 안내도 제공하였다.'],
19:['3주차 당시 개인 기록은 메모리에만 보관하였으며 영구 저장·중단 경기 복구는 4주차 과제로 남겼다. Android 실기기 통신·저장소·화면 확인, 최종 APK와 제출 자료는 후속 검증 대상이다. 실제 리그 분포와 비교하는 반복 시뮬레이션은 5주차 범위로 구분하였다.'],
20:['5 활동 정리와 다음 계획'],
21:['데이터 준비부터 예측·가상 경기·결과·채점까지 이어지는 앱 흐름을 완성하였다. 다음 단계는 개인 기록과 중단 경기의 기기 저장·복원 및 재실행 후 중복 채점 방지이다. 현재 저장소에서는 4·5주차도 완료되어 있으나 해당 성과는 이번 3주차 성과와 구분하였다.'],
22:['작성 근거: README의 3주차 진행 기록과 2026-11-19 검증 보고서 3종. 주차는 개발 단계이며 실제 활동 기간은 별도 지정되지 않았다. 현재 목업은 2026-11-25 코드에 맞춰 별도로 갱신하였다.']}
for i, vals in content.items():
    runs=ps[i].findall('w:r',ns)
    assert len(runs)==len(vals),(i,len(runs),len(vals))
    for r,t in zip(runs,vals):
        text=r.find('w:t',ns); assert text is not None
        text.text=t
parts['word/document.xml']=E.tostring(doc,encoding='UTF-8',xml_declaration=True,standalone=True)
for name in ['word/footer1.xml','docProps/core.xml']:
    if name in parts:
        s=parts[name].decode('utf8').replace('2주차','3주차').replace('확률 기반 Dart 가상야구 경기 엔진 구현','Flutter 화면 구현과 Dart 경기 엔진 연결')
        parts[name]=s.encode('utf8')
settings=E.fromstring(parts['word/settings.xml']); update=E.SubElement(settings,'{'+ns['w']+'}updateFields'); update.set('{'+ns['w']+'}val','true'); parts['word/settings.xml']=E.tostring(settings,encoding='UTF-8',xml_declaration=True,standalone=True)
final=out/'KBO_3주차_활동보고서.docx'
with ZipFile(final,'w',ZIP_DEFLATED) as z:
    for n,b in parts.items(): z.writestr(n,b)
contract=f'''# 3주차 보고서 양식 계약
참조: {ref}\nSHA256: {hashlib.sha256(ref.read_bytes()).hexdigest()}
페이지: Letter 세로 12240 × 15840 twip, 상하 1000, 좌우 1134. 섹션 1개, 두 페이지 구성.
글꼴: 맑은 고딕 11pt, 행간 330twip, 문단 뒤 120twip. Title 19pt, Heading1 13.5pt 검정 굵게.
슬롯: document.xml body p[0] 제목, p[1] 프로젝트, p[2:4] 활동 메타, p[4:11] 첫 페이지, p[11] 페이지 나눔 보존, p[12:23] 둘째 페이지.
본문 각 run의 텍스트만 교체. footer1.xml의 주차, core.xml 제목/설명, settings.xml updateFields만 변경 가능.
styles/relationships/numbering/sectPr와 나머지 parts는 바이트 보존. PAGE 필드는 Word에서 갱신.
표/이미지/콘텐츠 컨트롤 없음. 원본 DOCX 보존.
렌더링: render_docx.py 실행 시 soffice.exe 미설치로 실패. 대체 HTML은 문단별 텍스트·서식 확인용이며 Word 렌더링과 동일하다고 보장하지 않음.
'''
(qa/'artifact.md').write_text(contract,encoding='utf8')
# A readable layout proxy for QA when the packaged LibreOffice is unavailable.
pages=[[],[]]; page=0
for i,p in enumerate(ps):
    if i==11: page=1;continue
    vals=content[i]; style='title' if i==0 else 'heading' if i in [4,6,12,17,20] else ''
    text=''.join(html.escape(t) if k else ('<b>'+html.escape(t)+'</b>' if len(vals)>1 else html.escape(t)) for k,t in enumerate(vals))
    pages[page].append(f'<p class="{style}">{text}</p>')
style='<style>*{box-sizing:border-box}body{margin:0;background:#ddd;font-family:"Malgun Gothic",sans-serif}article{width:816px;height:1056px;background:#fff;margin:20px auto;padding:67px 75.6px;position:relative}p{font-size:14.6667px;line-height:22px;margin:0 0 8px}.title{font-size:25.333px;font-weight:700;margin-bottom:14.667px}.heading{font-size:18px;font-weight:700;margin-top:14.667px;margin-bottom:6.667px}footer{position:absolute;bottom:32px;right:75.6px;font-size:12px;color:#666}</style>'
(qa/'report-layout.html').write_text('<!doctype html><meta charset="utf-8">'+style+''.join('<article>'+''.join(p)+f'<footer>KBO 프로젝트 | 3주차 | {i+1}</footer></article>' for i,p in enumerate(pages)),encoding='utf8')
print('Created',final)
