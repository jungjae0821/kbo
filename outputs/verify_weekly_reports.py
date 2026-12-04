from pathlib import Path
from zipfile import ZipFile
import xml.etree.ElementTree as ET

WORD_NS = '{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'

files = list(Path(__file__).parent.glob('KBO_*주차_활동보고서.docx'))
assert {file.name for file in files} == {f'KBO_{week}주차_활동보고서.docx' for week in range(1, 6)}
for file in files:
    with ZipFile(file) as archive:
        assert archive.testzip() is None
        for name in archive.namelist():
            if name.endswith('.xml'):
                ET.fromstring(archive.read(name))
        document = ET.fromstring(archive.read('word/document.xml'))
    paragraphs = document.findall('.//' + WORD_NS + 'p')
    assert len(paragraphs) > 20
    text = '\n'.join(
        ''.join(node.text or '' for node in paragraph.findall('.//' + WORD_NS + 't'))
        for paragraph in paragraphs
    )
    assert '활동 목표와 결과' in text and '다음 계획' in text
    print(file.name, file.stat().st_size, 'bytes', len(paragraphs), 'paragraphs OK')
