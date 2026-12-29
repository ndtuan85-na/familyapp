from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]
def read(f):return (root/f).read_text()
class QuickSupplierContract(unittest.TestCase):
    def test_add_visible_even_with_no_matches(self):
        picker=read('lib/customer_search.dart')
        self.assertIn("FilledButton.tonalIcon(onPressed:adding?null:_add",picker)
        self.assertLess(picker.index("label:const Text('Thêm nhà cung cấp mới')"),picker.index('if(results.isEmpty)'))
        self.assertIn('widget.onAdd(context,query.trim())',picker)
        self.assertIn('Navigator.pop(context,result)',picker)
    def test_both_purchase_forms_choose_shared_id(self):
        s=read('lib/v2_screen.dart')
        self.assertIn('onAdd:_addPurchaseSupplier',s)
        self.assertIn("partyId=result['id'];_selectedSupplier=result",s)
        self.assertIn("onPressed: () async => _selectPurchaseSupplier(await _addPurchaseSupplier(context,''))",s)
        self.assertIn('expectedHousehold:_formHousehold!,expectedActor:_formOwner!',s)
        e=read('lib/purchase_edit_screen.dart')
        self.assertIn('onAdd:_addSupplier',e)
        self.assertIn("party=result['id']",e)
        self.assertIn("'counterpartyId':party",e)
    def test_catalog_only_transaction_retry_and_duplicate_guard(self):
        api=read('lib/v2_api.dart').split('static Future<Map<String,String>> createSupplierForPurchase',1)[1].split('/// Update prices only',1)[0]
        for x in ["collection('suppliers')",'tx.get(target)','if(old.exists)','data.entries.every','FamilyServer.session(expectedHousehold,expectedActor)','FamilyServer.runTransaction','contactsSharePhone','if(duplicate.isNotEmpty)','tx.set(target']:
            self.assertIn(x,api)
        for x in ["collection('stock')","collection('balances')","collection('orders')","collection('cashJournal')",'SetOptions(merge: true)']:
            self.assertNotIn(x,api)
if __name__=='__main__':unittest.main(verbosity=2)
