from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]
catalog=(root/'lib/customer_group_catalog.dart').read_text()
rules=(root/'firestore.rules').read_text()
class CatalogContract(unittest.TestCase):
    def test_independent_transaction_and_no_accounting(self):
        self.assertIn("collection('customerGroups')",catalog)
        self.assertIn("FamilyServer.runTransaction<String>",catalog)
        self.assertIn("if (old.exists)",catalog)
        self.assertIn("FamilyServer.session(household, actor)",catalog)
        for col in ('stock','balances','documents','orders','cashFunds'):
            self.assertNotIn("collection('%s')"%col,catalog)
    def test_isolated_rule(self):
        r=rules.split('match /households/{hid}/customerGroups/{groupId}',1)[1].split('match /households/{hid}/{collection}',1)[0]
        for expected in ('isMember(hid)','advancing(hid)','hasOnly','request.auth.uid','request.time','allow update, delete: if false'):
            self.assertIn(expected,r)
    def test_visible_management_and_shared_options(self):
        self.assertIn('Quản lý / thêm nhóm khách hàng',(root/'lib/master_data_screen.dart').read_text())
        for f in ('master_data_screen.dart','preorder_screen.dart','sales_delivery_screen.dart','v2_screen.dart','customer_group_picker.dart'):
            self.assertIn('CustomerGroupOptions',(root/'lib'/f).read_text())
if __name__=='__main__':unittest.main(verbosity=2)
