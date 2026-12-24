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

    def test_create_route_has_fixed_kind_and_no_second_menu(self):
        form = CREATE.split("class _BookkeepingState", 1)[1].split("class CloudAccessRequiredScreen", 1)[0]
        self.assertIn("required this.initialKind", CREATE)
        self.assertIn("late final String kind = widget.initialKind", form)
        self.assertNotIn("SegmentedButton", form)
        self.assertNotIn("OrderManagementScreen(", form)
        self.assertIn("kind == 'purchase' ? 'Nhập hàng' : 'Bán hàng'", form)

    def test_every_entry_point_selects_explicit_kind_and_order(self):
        home = (ROOT / "lib/family_home.dart").read_text()
        legacy = (ROOT / "lib/screens.dart").read_text()
        for source in (home, legacy, CREATE):
            self.assertNotIn("BookkeepingScreen()", source)
            self.assertNotIn("OrderManagementScreen()", source)
        actions = home.split("Widget _quickActions()", 1)[1].split("Widget _overview()", 1)[0]
        self.assertLess(actions.index("'Nhập hàng'"), actions.index("'Bán hàng'"))
        overview = home.split("Widget _overview()", 1)[1].split("Widget _orders()", 1)[0]
        orders = home.split("Widget _orders()", 1)[1].split("Widget _inventory()", 1)[0]
        for section in (overview, orders):
            self.assertLess(section.index("_tile('Phiếu nhập'"), section.index("_tile('Đơn bán & giao hàng'"))
        dashboard = home.split("class _OverviewDataState", 1)[1]
        self.assertLess(dashboard.index("Text('Phiếu nhập'"), dashboard.index("Text('Đơn bán & giao hàng'"))
        cloud = CREATE.split("class CloudDataScreen", 1)[1]
        for source in (cloud, legacy):
            self.assertLess(source.index("BookkeepingScreen(initialKind: 'purchase')"), source.rindex("BookkeepingScreen(initialKind: 'sale')"))
            self.assertLess(source.index("OrderManagementScreen(initialKind: 'purchase')"), source.index("OrderManagementScreen(initialKind: 'sale')"))

    def test_separate_management_and_all_pending_days(self):
        manage = (ROOT / "lib/order_management_screen.dart").read_text()
        self.assertIn("late final String kind", manage)
        self.assertIn("return const SalesDeliveryScreen();", manage)
        self.assertNotIn("SegmentedButton", manage)
        self.assertNotIn("onPurchase", DELIVERY)
        self.assertIn("String status = 'pending';", manage)
        self.assertIn("String dateMode = 'all';", manage)
        self.assertIn("if (dateMode == 'all') return true;", manage)

    def test_existing_status_contract(self):
        self.assertIn("'status': 'pending'", API)
        self.assertIn("'status': 'confirmed'", API)
        self.assertIn("if (o['status'] == 'confirmed')", API)
        self.assertIn("bool get delivered => status == 'confirmed'", REPORT)
        self.assertIn("bool get pending => status == 'pending'", REPORT)

if __name__ == "__main__":
    unittest.main(verbosity=2)
