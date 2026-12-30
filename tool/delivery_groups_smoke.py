import sys, zipfile, xml.etree.ElementTree as ET
from pathlib import Path
ns={'s':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
def read(name):
    with zipfile.ZipFile(Path(sys.argv[1])/name) as z:
        assert z.testzip() is None
        for filename in z.namelist(): ET.fromstring(z.read(filename))
        root=ET.fromstring(z.read('xl/worksheets/sheet1.xml'))
        cells={}
        for c in root.findall('.//s:c',ns):
            t=c.find('s:is/s:t',ns)
            cells[c.attrib['r']]=t.text if t is not None else c.find('s:v',ns).text
        assert root.find('.//s:f',ns) is None
        return cells,root.find('s:autoFilter',ns).attrib['ref']
p,f=read('pending.xlsx')
assert [p[f'A{i}'] for i in range(1,6)]==['Nhóm khách','Khu A','Khu B','Ngoại viện','Chưa phân nhóm']
assert p['B2']=='A' and p['C2']=='1,5 kg Cá thu (Làm sạch)' and f=='A1:D5'
s,f=read('sales.xlsx')
assert [s[f'A{i}'] for i in range(2,8)]==['Khu A','Khu A','Khu B','Khu B','Ngoại viện','Chưa phân nhóm']
assert s['E2']=='120000' and f=='A1:I7'
print('Grouped Excel smoke: PASS (both workbooks)')
