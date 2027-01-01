# Policy P-014: High-velocity transactions on new accounts

**Section 3.2**: When a customer with account tenure < 30 days produces more
than 5 transactions in a 24-hour window where the average amount exceeds
their first-week median by more than 3x, the transactions in that window
should be routed to human review regardless of individual transaction risk
score.

**Section 3.3**: Reviewers should consider:
- Geographic dispersion of merchants
- Whether the customer's identity verification was at the elevated tier
- Whether any prior reports are associated with the funding instrument

**Section 3.4 — Recommended actions**:
- If the pattern matches a known fraud ring signature, freeze the account
  and escalate to fraud operations
- If the pattern is plausible but unusual, request additional verification
- If the pattern is consistent with legitimate use (e.g. business travel
  with verified context), clear with documentation
