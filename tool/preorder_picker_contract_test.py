from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]
picker=(root/'lib/preorder_product_editor.dart').read_text()
screen=(root/'lib/preorder_screen.dart').read_text()
api=(root/'lib/v2_api.dart').read_text()
class PickerContract(unittest.TestCase):
    def test_live_results_and_no_dropdown(self):
        self.assertIn('CustomerSearch.ordered',picker)
        self.assertIn('search.text',picker)
        self.assertIn('SliverChildBuilderDelegate',picker)
        self.assertNotIn('DropdownButton',picker)
        self.assertIn('onChanged: (_) => setState',picker)
    def test_new_item_selected_and_parent_catalog_retained(self):
        self.assertIn('widget.products[result.id] = result.data',picker)
        self.assertIn('selectProduct(result.id)',picker)
        self.assertIn('products: Map<String,Map<String,dynamic>>.of(products)',screen)
        self.assertIn('FamilyApi.createProductForPurchase(expectedHousehold:h,expectedActor:a',screen)
    def test_existing_session_and_catalog_only(self):
        self.assertIn("if(!valid)throw StateError",screen)
        quick=api.split('static Future<QuickProductResult> createProductForPurchase',1)[1].split('/// Create a supplier only',1)[0]
        self.assertIn('FamilyServer.runTransaction',quick)
        self.assertIn('Source.server',quick)
        self.assertNotIn("collection('stock')",quick)
        self.assertNotIn("collection('balances')",quick)
        self.assertIn('created:false',quick)
if __name__=='__main__':unittest.main(verbosity=2)
