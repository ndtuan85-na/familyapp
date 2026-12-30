from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]
class PaymentDefaultContract(unittest.TestCase):
    def test_settlement_default_order_and_selected_payload(self):
        s=(root/'lib/balance_screen.dart').read_text()
        self.assertIn("String method='Chuyển khoản'",s)
        self.assertIn("DropdownMenuItem(value:'Chuyển khoản',child:Text('Chuyển khoản')),DropdownMenuItem(value:'Tiền mặt'",s)
        self.assertIn("'paymentMethod':method",s)
    def test_delivery_default_and_zero_payment(self):
        s=(root/'lib/sales_delivery_screen.dart').read_text()
        self.assertIn("var method = 'bank', fund = 'self'",s)
        self.assertIn("DropdownMenuItem(value:'bank',child:Text('Chuyển khoản')),DropdownMenuItem(value:'cash'",s)
        self.assertIn("method:paid>0?method:'cash',fund:paid>0?fund:'self'",s)
        self.assertIn("deliveryMethod:payment?.method??'cash'",s)
if __name__=='__main__':unittest.main(verbosity=2)
