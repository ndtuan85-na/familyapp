# v0.1.3
Fix empty optional fee/discount/payment fields causing FormatException before enqueue. Hidden fee/discount fields are zeroed according to order kind. Validate whole VND and log save exceptions with stack. No database migration or queue deletion. Flutter SDK unavailable in build environment; run flutter test and verify purchase/sale on staging before production.
