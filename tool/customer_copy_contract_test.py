from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]
picker=(root/'lib/v2_screen.dart').read_text().split('class _OrderCustomerPickerState',1)[1].split('class _ProductPicker',1)[0]
report=(root/'lib/sales_delivery_screen.dart').read_text()
copy=(root/'lib/customer_order_text.dart').read_text()
class CustomerCopy(unittest.TestCase):
    def test_add_customer_above_scroll(self):
        self.assertLess(picker.index("Key('sale-add-customer-top')"),picker.index('Expanded(child:CustomScrollView'))
        self.assertIn('_CustomerChoice.newCustomer(query.trim())',picker)
        self.assertIn('childCount:matches.length',picker)
        self.assertNotIn('matches.length+1',picker)
        self.assertIn('CustomerSearch.ordered',picker)
    def test_copy_per_order_button_and_total_visible(self):
        self.assertIn('copy-customer-order:',report)
        self.assertIn('customerOrderText(row)',report)
        self.assertIn('Clipboard.setData(ClipboardData(text:text))',report)
        self.assertIn('Tổng tiền: ${_vnd(row.total)}',report)
        self.assertIn('if(row.pending||row.delivered)',report)
    def test_read_only_stored_amounts_and_privacy(self):
        self.assertIn("line['total']",copy)
        self.assertIn('sum!=gross',copy)
        self.assertIn('row.total',copy)
        self.assertIn('pendingQuantity(quantity)',copy)
        for key in ('row.phone','row.creator','row.confirmer','row.group','row.paid','row.unpaidAtOrder'):
            self.assertNotIn(key,copy)
if __name__=='__main__':unittest.main(verbosity=2)
