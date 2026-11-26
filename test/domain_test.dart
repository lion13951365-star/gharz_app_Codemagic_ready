import 'package:flutter_test/flutter_test.dart';
import 'package:sandogh_yar/domain/ledger.dart';
import 'package:sandogh_yar/domain/loan_score.dart';
void main(){
 test('ledger distinguishes deposits and withdrawals',(){expect(Ledger.net({'share':100,'saving_in':50,'opening_saving':25,'saving_out':20,'loan_given':30,'grant':10}),135);});
 test('score reweights without prior loan history',(){final s=LoanScore.calculate(averageSaving:100,target:100,timelyShares:4,dueShares:4,timelyInstallments:0,dueInstallments:0,savingWeight:50,shareWeight:20,repaymentWeight:30);expect(s.hasLoanHistory,false);expect(s.total,closeTo(100,0.01));});
 test('does not penalize unconfigured contribution periods',(){final s=LoanScore.calculate(averageSaving:100,target:100,timelyShares:0,dueShares:0,timelyInstallments:0,dueInstallments:0,savingWeight:50,shareWeight:20,repaymentWeight:30);expect(s.total,100);});
 test('score stays within zero and one hundred',(){final s=LoanScore.calculate(averageSaving:200,target:100,timelyShares:5,dueShares:5,timelyInstallments:5,dueInstallments:5,savingWeight:50,shareWeight:20,repaymentWeight:30);expect(s.total,100);});
}
