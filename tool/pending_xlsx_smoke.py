"""Validate the real Dart-emitted XLSX, using only stdlib."""
import sys, zipfile, xml.etree.ElementTree as ET
ns={'s':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
with zipfile.ZipFile(sys.argv[1]) as z:
    assert z.testzip() is None
    for name in z.namelist():
        ET.fromstring(z.read(name))
    root=ET.fromstring(z.read('xl/worksheets/sheet1.xml'))
    cells={c.attrib['r']:c.find('s:is/s:t',ns).text for c in root.findall('.//s:c',ns)}
    assert cells['A2']=='Chưa phân nhóm'
    assert cells['B2']=='Nguyễn Văn A & B'
    assert cells['C2']=='1,5 kg cá thu'
    assert len(root.findall('.//s:row',ns))==2
    assert root.find('.//s:f',ns) is None
print('Pending XLSX smoke: PASS')
