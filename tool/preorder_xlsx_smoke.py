import sys, zipfile, xml.etree.ElementTree as ET
with zipfile.ZipFile(sys.argv[1]) as z:
    assert z.testzip() is None
    for name in z.namelist():
        if name.endswith(('.xml','.rels')):ET.fromstring(z.read(name))
    xml=z.read('xl/worksheets/sheet1.xml').decode()
    assert 'Cá &amp; mực' in xml and '1,5 kg' in xml and 'Làm sạch' in xml
print('Supplier demand XLSX smoke: PASS')
