# Custom Stablecoin UUPS

Collateral-backed stablecoin engine behind a UUPS proxy.
V1 mint is fee-free. After upgrade to V2, each mint charges a flat $1 fee to treasury.
Collateral and debt stay the same after upgrade. Mock collateral is in the test file.

Run tests:
```bash
forge test
```
