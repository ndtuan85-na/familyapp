"""Static checks for navigation and partner data preservation."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
def read(name):return (ROOT/name).read_text()
class NavigationContract(unittest.TestCase):
    def test_six_tabs_in_order_and_embedded_debt(self):
        home=read('lib/family_home.dart')
        nav=home.split('destinations: const [',1)[1].split('],',1)[0]
        labels=["label: 'Tổng quan'","label: 'Phiếu'","label: 'Kho'","label: 'Công nợ'","label: 'Bảng giá'","label: 'Thêm'"]
        self.assertEqual([nav.index(x) for x in labels],sorted(nav.index(x) for x in labels))
        self.assertIn('(tab == 3 || tab == 4) ? Column',home)
        self.assertIn('Expanded(child:tab==3?_debtTab()',home)
        self.assertIn('embedded: true',home)
        self.assertIn('onBalances: () => setState(() => tab = 3)',home)
        self.assertIn('return widget.embedded?content:Scaffold',read('lib/balance_screen.dart'))
    def test_access_to_rare_features_preserved(self):
        home=read('lib/family_home.dart')
        more=home.split('Widget _more()',1)[1].split('Widget _updateCard()',1)[0]
        self.assertNotIn(" _tile('Công nợ'",more)
        self.assertIn('partnersOnly: true',more)
        self.assertIn('const _SettingsScreen()',more)
        self.assertIn('PriceListScreen(key:',home)
        self.assertIn("_tile('Xuất dùng / biếu tặng'",home.split('Widget _inventory()',1)[1].split('Widget _more()',1)[0])
        settings=home.split('class _SettingsScreenState',1)[1].split('Widget _heading',1)[0]
        for token in ('exportBackupJson(await FamilyApi.exportJson())','BackupInspectionScreen()','PendingSyncScreen()','HomeScreen()','Cài lên iPhone'):
            self.assertIn(token,settings)
    def test_partner_edit_search_contact_and_debt(self):
        master=read('lib/master_data_screen.dart')
        for token in ('CustomerSearch.matches','PhoneContactsScreen()','contactsSharePhone','_partyForm(id:doc.id,existing:row)','PartyDebtScreen(','_stream(\'balances\')','FamilyApi.deleteMasterItem(kind, id)','requireExisting:id!=null'):
            self.assertIn(token,master)
        self.assertIn('if(requireExisting&&!old.exists)',read('lib/v2_api.dart'))
    def test_stock_alert_navigation_and_read_only(self):
        home=read('lib/family_home.dart')
        self.assertGreaterEqual(home.count("_tile('Cảnh báo kho hàng'"),2)
        self.assertIn('StockQuantity.from(d.data())',home)
        alerts=read('lib/stock_alert_screen.dart')
        self.assertIn("StockAlertScreen",alerts)
        self.assertIn("snapshots(includeMetadataChanges:true)",alerts)
        self.assertNotIn('runTransaction',alerts)
        self.assertNotIn('FamilyApi.',alerts)
        self.assertIn("StockLevel.reserved",alerts)
        logic=read('lib/stock_alerts.dart')
        self.assertIn("doc['status'] != 'posted'",logic)
        self.assertIn("physical - held",logic)
if __name__=='__main__':unittest.main(verbosity=2)
