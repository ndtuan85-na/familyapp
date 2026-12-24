"""Static regression guard: creation and delivery must remain separate UI actions.
This is not a Flutter runtime test. Ledger integration is covered by emulator smoke.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
CREATE = (ROOT / "lib/v2_screen.dart").read_text()
DELIVERY = (ROOT / "lib/sales_delivery_screen.dart").read_text()
REPORT = (ROOT / "lib/sales_report.dart").read_text()
API = (ROOT / "lib/v2_api.dart").read_text()

class SaleWorkflowContract(unittest.TestCase):
    def test_create_only_queues_creation(self):
        form = CREATE.split("class _BookkeepingState", 1)[1].split("class CloudAccessRequiredScreen", 1)[0]
        self.assertIn(".queueAndSync('createOrder', payload", form)
        self.assertNotIn("queueOrderAction(", form)
        self.assertNotIn("FamilyApi.confirmOrder(", form)
        self.assertNotIn("soldNow", form)
        self.assertIn("'Lưu đơn hàng'", form)

    def test_separate_confirmation_and_filtering(self):
        self.assertIn("filter = widget.initialFilter", DELIVERY)
        self.assertIn("SaleFilter.pending", DELIVERY)
        self.assertIn("sync.queueOrderAction(confirm ? 'confirmOrder' : 'cancelOrder'", DELIVERY)
        self.assertIn("onPressed: enabled ? () => _action([row], confirm: true) : null", DELIVERY)
        self.assertIn("'Xác nhận đã giao'", DELIVERY)
        self.assertIn("SaleFilter.delivered => 'Đã giao'", REPORT)
        self.assertIn("SaleFilter.pending => pending", REPORT)
        self.assertIn("SaleFilter.delivered => delivered", REPORT)
        self.assertIn("salesCsv(rows", DELIVERY)

    def test_existing_status_contract(self):
        self.assertIn("'status': 'pending'", API)
        self.assertIn("'status': 'confirmed'", API)
        self.assertIn("if (o['status'] == 'confirmed')", API)
        self.assertIn("bool get delivered => status == 'confirmed'", REPORT)
        self.assertIn("bool get pending => status == 'pending'", REPORT)

if __name__ == "__main__":
    unittest.main(verbosity=2)
