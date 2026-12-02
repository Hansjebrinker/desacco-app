-- Test data for LOCAL development and preview branches only.
-- Every name, phone and ID here is made up. Never put real borrower data in this file.

insert into public.mentors (short_name, full_name, role) values
  ('Test Mentor', 'Test Mentor One', 'Committee'),
  ('Second Mentor', 'Test Mentor Two', 'Committee');

insert into public.applicants (des_nr, name, business, sector, location, phone_mpesa, id_number, requested_kes, status, applied, source) values
  ('DES-001', 'Test Borrower One', 'Test Joinery', 'Services', 'Test Ward, Nairobi', '0700 000 001', '00000001', 43000, 'Active', '2026-03-02', 'Seed'),
  ('DES-002', 'Test Borrower Two', 'Test Car Wash', 'Services', 'Test Ward, Kilifi', '0700 000 002', '00000002', 33000, 'Active', '2025-06-10', 'Seed'),
  ('DES-003', 'Test Applicant Three', 'Test Produce', 'Retail', 'Test Ward, Nairobi', '0700 000 003', '00000003', 38000, 'Pending', '2026-09-04', 'Seed');

insert into public.loans (loan_id, des_nr, mentor, investment_item, category, amount_kes, start_month, grace_months, term_months, monthly_payment_kes) values
  ('L-001', 'DES-001', 'Test Mentor', 'Planer and thicknesser', 'Tools and equipment', 43000, '2026-03-01', 1, 10, 4300),
  ('L-002', 'DES-002', null, 'Pressure washer', 'Tools and equipment', 33000, '2025-07-01', 1, 11, 3000);

insert into public.payments (paid_on, mpesa_code, amount_kes, from_phone, loan_id, source, recorded_by) values
  ('2026-04-20', 'TESTAAAA01', 4300, '0700 000 001', 'L-001', 'M-PESA SACCO', 'Seed'),
  ('2026-05-19', 'TESTAAAA02', 4300, '0700 000 001', 'L-001', 'M-PESA SACCO', 'Seed'),
  ('2026-06-24', 'TESTAAAA03', 4300, '0700 000 001', 'L-001', 'M-PESA SACCO', 'Seed'),
  ('2025-08-20', 'TESTAAAA04', 3000, '0700 000 002', 'L-002', 'M-PESA SACCO', 'Seed');

insert into public.settings (key, value) values
  ('Instalment due day', '20'),
  ('Reserve (KES)', '20000'),
  ('Max borrowers per mentor', '4');
