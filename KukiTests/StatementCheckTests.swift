import XCTest
@testable import Kuki

/// Respuestas de la IA inventadas (mismo formato que el esquema del servidor).
final class StatementCheckTests: XCTestCase {
    func decode(_ json: String) -> StatementResult { try! JSONDecoder().decode(StatementResult.self, from: Data(json.utf8)) }

    let card = """
    {"document_type":"credit_card","bank":"Bancolombia","currency":"COP","period_start":"2026-08-17","period_end":"2026-09-15",
     "summary":{"product_last4":"1234","previous_balance":400000,"total_credits":150000,"total_debits":30000,"current_balance":330000,
       "credit_limit":2000000,"minimum_payment":38000,"total_payment":330000,"payment_due_date":"2026-10-05",
       "interest_charged":8000,"late_interest":0,"fees":21000,"purchase_rate_ea":29.2},
     "installments":[{"description":"TIENDA ONLINE","date":"2026-08-11","original_amount":300000,"current_installment":2,
       "total_installments":36,"installment_amount":8600,"rate_ea":29.2,"pending_balance":290000}],
     "movements":[{"date":"2026-09-15","description":"CUOTA DE MANEJO","amount":21000,"kind":"fee"},
                  {"date":"2026-09-02","description":"ABONO DEBITO AUTOMATICO","amount":150000,"kind":"payment"}]}
    """

    func testCardChecksAndDebt() {
        let r = decode(card)
        XCTAssertTrue(StatementCheck.warnings(r).isEmpty)
        // Compra pequeña a 36 cuotas: se señala con lo que costará en intereses (según el motor)
        let expensive = StatementCheck.expensiveInstallments(r)
        XCTAssertEqual(expensive.count, 1)
        XCTAssertEqual(expensive[0].extraInterest, DebtEngine.schedule(balance: 290_000, ea: 29.2, payment: 8_600)!.interest)

        let debt = StatementImport.proposedDebt(r)!
        XCTAssertEqual(debt.name, "Tarjeta Bancolombia ****1234")
        XCTAssertEqual(debt.target, 330_000)
        XCTAssertEqual(debt.monthlyPayment, 38_000)
        XCTAssertEqual(debt.interestRate, 29.2)
        XCTAssertEqual(debt.paymentDay, 5)
        XCTAssertEqual(debt.debtType, .card)

        // La cuota de manejo se propone; el abono a la tarjeta no (no es gasto nuevo)
        let rows = StatementImport.rows(r, existing: [])
        XCTAssertEqual(rows.map(\.selected), [true, false])

        // Si la IA confunde el cupo disponible con la deuda, se avisa
        var wrong = r
        wrong.summary.current_balance = 100_000      // menos que lo que falta de las cuotas (290 mil)
        XCTAssertFalse(StatementCheck.warnings(wrong).isEmpty)
        // Una compra diferida de un periodo anterior no entra como movimiento
        wrong.movements.append(.init(date: "2026-06-22", description: "AMPLIACION DE PLAZO", amount: 7_000_000, kind: .expense))
        XCTAssertEqual(StatementImport.rows(wrong, existing: []).count, 2)
    }

    func testAccountBalanceAndDuplicates() {
        let account = """
        {"document_type":"savings_account","bank":"Bancolombia","currency":"COP","period_start":"2026-07-01","period_end":"2026-09-30",
         "summary":{"product_last4":null,"previous_balance":1000000,"total_credits":500000,"total_debits":300000,"current_balance":1200000,
           "credit_limit":null,"minimum_payment":null,"total_payment":null,"payment_due_date":null,
           "interest_charged":null,"late_interest":null,"fees":null,"purchase_rate_ea":null},
         "installments":[],
         "movements":[{"date":"2026-07-03","description":"COMPRA EN TEXACO LA","amount":50000,"kind":"expense"},
                      {"date":"2026-07-05","description":"TRANSFERENCIA DESDE NEQUI","amount":500000,"kind":"income"},
                      {"date":"2026-07-06","description":"PAGO AUTOM TC VISA","amount":250000,"kind":"payment"}]}
        """
        var r = decode(account)
        XCTAssertTrue(StatementCheck.warnings(r).isEmpty)

        // Ya anotado por SMS: mismo valor, un día de diferencia → repetido y sin marcar
        let sms = Movement(title: "Texaco", category: .transport, amount: -50_000,
                           date: StatementImport.date("2026-07-04", fallback: .now))
        let rows = StatementImport.rows(r, existing: [sms])
        XCTAssertTrue(rows[0].duplicate)
        XCTAssertFalse(rows[0].selected)
        XCTAssertEqual(rows[0].title, "Texaco LA")
        XCTAssertEqual(rows[1].category, .income)
        XCTAssertFalse(rows[2].selected)

        // Si el saldo no cuadra, se avisa
        r.summary.current_balance = 900_000
        XCTAssertFalse(StatementCheck.warnings(r).isEmpty)
        XCTAssertNil(StatementImport.proposedDebt(r))
    }

    func testSignsFromRunningBalance() {
        let json = """
        {"document_type":"savings_account","bank":"X","currency":"COP","period_start":"2026-07-01","period_end":"2026-07-31",
         "summary":{"product_last4":null,"previous_balance":1000,"total_credits":500,"total_debits":200,"current_balance":1300,
           "credit_limit":null,"minimum_payment":null,"total_payment":null,"payment_due_date":null,
           "interest_charged":null,"late_interest":null,"fees":null,"purchase_rate_ea":null},
         "installments":[],
         "movements":[{"date":"2026-07-02","description":"TRANSFERENCIA DESDE NEQUI","amount":500,"kind":"expense","balance_after":1500},
                      {"date":"2026-07-03","description":"COMPRA EN TIENDA","amount":200,"kind":"income","balance_after":1300}]}
        """
        let r = StatementImport.fixedSigns(decode(json))
        XCTAssertEqual(r.movements.map(\.kind), [.income, .expense])   // la IA los tenía al revés
    }
}
