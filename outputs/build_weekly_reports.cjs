const fs = require('fs');
const path = require('path');
const {Document,Packer,Paragraph,TextRun,HeadingLevel,PageBreak,Footer,AlignmentType,PageNumber}=require('docx');
const out=__dirname;
const p=t=>new Paragraph({children:[new TextRun(t)],spacing:{after:120,line:330}});
const h=t=>new Paragraph({text:t,heading:HeadingLevel.HEADING_1,spacing:{before:220,after:100},keepNext:true});
const sub=(a,b)=>new Paragraph({children:[new TextRun({text:a+'  ',bold:true}),new TextRun(b)],spacing:{after:120,line:330}});
const br=()=>new Paragraph({children:[new PageBreak()]});
function make(week,topic,pages){
 const children=[new Paragraph({text:`${week}주차 활동 보고서`,heading:HeadingLevel.TITLE}),p('KBO 시즌 기록 기반 가상야구 및 승부 예측 앱'),sub('활동 주제',topic),sub('활동 구분',`6주 개발 계획 중 ${week}주차`),...pages[0],br(),...pages[1]];
 return new Document({creator:'',title:`${week}주차 활동 보고서`,description:topic,styles:{default:{document:{run:{font:'맑은 고딕',size:22,color:'000000'},paragraph:{spacing:{line:330,after:120}}}},paragraphStyles:[{id:'Title',name:'Title',basedOn:'Normal',next:'Normal',run:{font:'맑은 고딕',size:38,bold:true,color:'000000'},paragraph:{spacing:{after:220}}},{id:'Heading1',name:'heading 1',basedOn:'Normal',next:'Normal',run:{font:'맑은 고딕',size:27,bold:true,color:'000000'},paragraph:{keepNext:true}}]},sections:[{properties:{page:{size:{width:12240,height:15840},margin:{top:1000,bottom:1000,left:1134,right:1134}}},footers:{default:new Footer({children:[new Paragraph({alignment:AlignmentType.RIGHT,children:[new TextRun({text:`KBO 프로젝트  |  ${week}주차  |  `,size:18,color:'666666'}),new TextRun({children:[PageNumber.CURRENT],size:18})]})]})},children}]});
}
const week1=make(1,'시즌 데이터 준비와 앱 화면 흐름 설계',[[
 h('1 활동 목표와 결과'),p('가상 경기 계산에 사용할 2026 KBO 정규시즌 데이터를 확보하고, 데이터 구조와 화면 흐름을 설계하였다. 수집 기록을 공식 기록과 대조한 뒤 팀 10개, 공식 선수 591명, 팀별 라인업 10개를 포함한 시즌 JSON을 생성하여 2주차 경기 엔진 개발의 입력 자료를 준비하였다.'),
 h('2 주요 활동 내용'),
 sub('시즌 선정과 데이터 수집','Sportradar API를 검증하고 2026 정규시즌을 대상으로 팀 정보와 종료 경기 720건을 확인하였다. 경기 원본 720건과 선수 통계 719건을 확보했으며, 재실행 시 이어받기, 중복 제거, 손상 파일 재검사와 API 제한 오류 처리를 구현하였다.'),
 sub('데이터 합산과 공식 기록 대조','Python으로 팀·선수 시즌 통계를 합산하였다. 공급처 기준 선수 ID 668개와 선수·팀 조합 674개를 집계하고, KBO 공식 경기 720건을 대조하였다. 관측 합계와 공식 수정본을 구분하여 팀 10개와 공식 선수 591명의 시즌 기록을 정리하였다.'),
 sub('선수 식별과 자동 라인업 구성','공급처 선수 ID 668개 중 575개를 확인하고 93개는 보류하였다. 자동 라인업은 공식 선수 ID를 사용하여 팀별 선발투수 1명과 타자 9명, 포지션 및 타순을 구성하였다.'),
 sub('데이터 계약과 화면 흐름 설계','시즌·팀·선수·라인업·확률 필드를 정의하고 버전과 원본 해시를 포함한 입력 계약을 확정하였다. 홈, 팀 선택, 전력 비교·예측, 경기 진행, 경기 결과, 개인 기록으로 이어지는 6개 화면의 구성안을 작성하였다.')
],[
 h('3 검증 결과와 산출물'),
 p('저장된 데이터 검증 결과에 따르면 팀 10개, 선수 591명, 라인업 10개가 확인되었다. 선정된 타자 90명과 선발투수 10명은 필수 통계, 소속, 포지션, 타순 및 팀 내·팀 간 중복 검사를 통과하였다. 원본 해시 일치 여부도 검사하였다.'),
 p('표본이 작은 선수는 타자 200 PA와 투수 200 BF의 리그 평균 사전 표본으로 보정하였다. 타격 PA가 0인 73개 프로필은 원본 값을 보존하고 평균 대체 사유를 남겼다. 필수 통계가 없거나 분모가 0인 선수는 자동 라인업에서 제외하였다.'),
 sub('주요 산출물','Python 수집·합산·공식 대조·선수 식별·라인업 생성 도구, season_dataset.json, dataset_validation_report.json, 시즌 데이터 계약, 데이터 명세 및 화면 구성안.'),
 h('4 문제점과 처리 내용'),
 p('2026년 5월 9일 롯데–KIA 경기의 공급처 선수 통계 1건은 누락 상태로 남아 있다. 공식 박스스코어 수정본을 별도로 확보하되 공급처 원본의 누락을 정상 수집으로 표시하지 않았다. 선수 ID 미연결 93개도 이름만으로 강제 연결하지 않고 보류하였다.'),
 p('이적 선수의 공식 시즌 합계를 팀별 재적 기간 기록으로 임의 배분하지 않았다. 공식 시즌 표에서 단일 팀으로 분류되는 선수만 해당 팀에 편입하고, 같은 선수가 여러 팀 라인업에 중복 포함되지 않도록 기준을 정하였다.'),
 h('5 활동 정리와 다음 계획'),
 p('원본 수집량과 실제 엔진에서 사용할 데이터의 검증 상태를 구분하는 기준을 마련하였다. 다음 주에는 확정한 시즌 JSON을 읽는 순수 Dart 엔진을 작성하고, 타석 결과 추첨, 주자 이동, 이닝 전환, 경기 종료와 동일 seed 재현 기능을 구현한다.'),
 p('작성 근거: 1주차 완료 시점의 README 기록과 데이터 명세(커밋 1dd2e4b), 저장된 데이터 검증 보고서. 주차는 개발 단계이며 실제 활동 기간은 별도 지정되지 않았다.')
]]);
const week2=make(2,'확률 기반 Dart 가상야구 경기 엔진 구현',[[
 h('1 활동 목표와 결과'),p('1주차에 준비한 시즌 JSON을 사용하여 Flutter 화면 없이 실행할 수 있는 순수 Dart 경기 엔진을 구현하였다. 타석별 확률 계산부터 주자·타순·이닝 관리와 경기 종료까지 연결하였으며, 초기 엔진 v1.0.0의 저장된 검증 결과는 27개 검사 통과, 실패 0개이다.'),
 h('2 주요 활동 내용'),
 sub('입력 모델과 검증','SeasonDataset에서 JSON을 읽고 지원 버전, 팀·선수 참조, 소속, 라인업 중복, 타순과 포지션을 검사하였다. 누락·음수·비정상 확률과 필수 통계가 불충분한 선정 선수 등 잘못된 입력을 거부하도록 구현하였다.'),
 sub('타석 확률 계산과 추첨','Python 생성기가 보정한 타자·투수 확률을 사건별 산술평균한 뒤 합이 1이 되도록 정규화하였다. 동일한 리그 평균 보정을 Dart에서 다시 적용하지 않았다. 초기 결과는 삼진, 볼넷, 단타, 2루타, 3루타, 홈런, 기타 아웃의 7종으로 구성하였다.'),
 sub('주자와 타순 상태 관리','볼넷의 강제 진루와 안타 종류별 주자 이동·득점을 처리하였다. 3아웃이면 주자를 정리하고 공수를 교대하며, 팀별 타순은 다음 이닝에도 이어지도록 관리하였다. step()은 한 타석, playToEnd()는 남은 경기 전체를 진행하도록 구성하였다.'),
 sub('경기 종료와 재현성','9회말 생략, 일반 끝내기, 끝내기 홈런의 전원 득점, 연장 및 무승부를 처리하였다. 경기 ID, 엔진·데이터 버전, seed와 난수 상태를 기록하고, 타석별 확률·추첨값·득점·전후 상태를 로그로 남겼다.')
],[
 h('3 검증 결과와 실행 예제'),
 p('outputs/week2_validation_report.json에 저장된 초기 검사 27개가 모두 통과하였다. 입력 오류 거부, 7종 결과 추첨, 난수 고정 벡터, 8가지 주자 배치의 볼넷 처리, 만루 안타, 주자 보존, 공수 교대와 타순 연속성, 경기 종료 및 재현성을 확인하였다.'),
 p('경기 종료 검사는 홈팀 우세 시 9회말 생략, 동점·원정팀 우세 시 9회말 진행, 끝내기와 끝내기 홈런, 연장 진입 및 최대 12회 무승부를 포함하였다. 동일 입력과 seed의 전체 JSON 재현, 한 타석씩 진행한 결과와 일괄 실행 결과의 일치도 검사하였다.'),
 sub('실행 예제','저장된 seed 42 예제는 KT 9 대 2 삼성, 9회 종료, 총 79타석이다. 이는 초기 엔진으로 계산한 가상 경기 결과이다.'),
 sub('주요 산출물','dart_engine/의 독립 Dart 엔진과 CLI 실행 예제, outputs/week2_validation_report.json, outputs/week2_example_game.json, 엔진 실행 안내.'),
 h('4 구현 한계와 후속 변경'),
 p('2주차 초기 엔진은 선발투수의 성적을 경기 전체에 적용하고, 도루·실책·병살·희생타·사구 등을 생략하거나 단순화하였다. 7종 결과와 최대 12회는 당시 구현 기준이다. 이후 앱 개발 단계에서 교체 기능이 추가되고 v2.0.0에서 8종 결과·최대 11회·상황 진루로 변경되었다.'),
 p('27개 검사 통과는 초기 상태 전이와 재현성 검증 결과이며, 실제 리그의 득점 분포나 예측 정확도를 검증한 결과는 아니다. 1,000회 반복 시뮬레이션과 확률 보정은 5주차 계획으로 남겼다.'),
 h('5 활동 정리와 다음 계획'),
 p('경기 계산을 UI와 분리하여 화면 개발과 관계없이 규칙을 검증할 수 있도록 구성하였다. 다음 주에는 Flutter의 6개 화면을 구현하고 시즌 데이터 로딩, 팀 선택, 전력 비교, 예측 확정, 경기 진행과 결과 표시를 엔진에 연결한다.'),
 p('작성 근거: 2주차 엔진 구현 기록(커밋 927d3db), 초기 검증 보고서와 seed 42 실행 로그. 검증 수치는 저장된 당시 결과를 인용했으며 이번 보고서 작성 과정에서 엔진 검사를 재실행한 것은 아니다.')
]]);
(async()=>{for(const [n,d] of [[1,week1],[2,week2]]){const f=path.join(out,`KBO_${n}주차_활동보고서.docx`);fs.writeFileSync(f,await Packer.toBuffer(d));console.log(f)}})();
