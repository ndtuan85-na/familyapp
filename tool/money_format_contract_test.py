"""Prevent new raw money controllers in known money entry flows."""
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def read(name):return (ROOT/'lib'/name).read_text()
class MoneyFormatContract(unittest.TestCase):
    def test_settlement_full_debt(self):
        s=read('balance_screen.dart')
        self.assertIn('amount=MoneyController()',s)
        self.assertIn('amount.setAmount(due)',s)
        self.assertIn("parseOrderAmount(amount.text",s)
    def test_all_money_forms(self):
        for name, patterns in {
            'v2_screen.dart':['paid = MoneyController','fee = MoneyController','discount = MoneyController','surcharge = MoneyController','price = MoneyController','salePrice = MoneyController','saleWholesale=MoneyController','thresholdPrice=MoneyController','line.price.setAmount','paid.setAmount','discount.setAmount','surcharge.setAmount'],
            'purchase_edit_screen.dart':['paid = MoneyController','fee = MoneyController','discount=MoneyController','prices.add(MoneyController','paid.setAmount','fee.setAmount','discount.setAmount'],
            'price_backup_screen.dart':['retail=MoneyController','wholesale=MoneyController'],
            'sales_delivery_screen.dart':['controller = MoneyController'],
            'expense_management_screen.dart':['amount = MoneyController'],
            'business_controls.dart':['amount=MoneyController'],
            'growth_dashboard.dart':['MoneyController(text:'],
            'screens.dart':['price = MoneyController','amount = MoneyController','c is MoneyController ? const [MoneyInput()]']
        }.items():
            with self.subTest(file=name):
                src=read(name)
                for token in patterns:self.assertIn(token,src)
                self.assertIn('MoneyInput()',src)
    def test_quantity_and_phone_are_not_money(self):
        s=read('v2_screen.dart')
        for token in ['qty = TextEditingController','factor = TextEditingController','threshold=TextEditingController','phoneController = TextEditingController']:
            self.assertIn(token,s)
        self.assertIn('quantities.add(TextEditingController',read('purchase_edit_screen.dart'))
        self.assertIn('quantity = TextEditingController',read('ledger_screen.dart'))
if __name__=='__main__':unittest.main(verbosity=2)
