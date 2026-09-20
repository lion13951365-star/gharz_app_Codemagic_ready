import 'package:flutter/foundation.dart';
import '../data/mock_data.dart';
import '../models/loan.dart';

final appState = AppState();

class AppState extends ChangeNotifier {
  bool managerMode = false;
  bool balanceVisible = true;
  final loans = MockData.loans;

  void toggleManagerMode() {
    managerMode = !managerMode;
    notifyListeners();
  }

  void toggleBalanceVisibility() {
    balanceVisible = !balanceVisible;
    notifyListeners();
  }

  void payInstallment(Loan loan) {
    if (loan.paidInstallments < loan.totalInstallments) {
      loan.paidInstallments++;
      loan.overdueDays = 0;
      notifyListeners();
    }
  }
}
