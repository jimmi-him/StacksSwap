# StacksSwap

An Automated Market Maker (AMM) that facilitates the synthetic bridging of BTC and STX, providing deep cross-chain liquidity for derivatives on the Stacks blockchain.

## Overview

StacksSwap is a decentralized exchange protocol built on the Stacks blockchain using Clarity smart contracts. It enables users to swap between STX and synthetic BTC (sBTC), provide liquidity to earn fees, and open leveraged derivative positions on the BTC/STX price.

## Features

### Core AMM Functionality
- **Token Swaps**: Exchange STX for synthetic BTC and vice versa using a constant product formula (x * y = k)
- **Liquidity Provision**: Add and remove liquidity to earn a share of trading fees
- **LP Tokens**: Receive liquidity provider tokens representing your share of the pool

### Derivative Trading
- **Leveraged Positions**: Open long or short positions on BTC/STX with leverage
- **PnL Calculation**: Automatic profit and loss calculation based on oracle price movements
- **Liquidation Protection**: Built-in liquidation price thresholds (20% adverse movement)

### Fee Structure
- **Swap Fee**: 0.3% (30 basis points) on all trades
- **Protocol Fee**: 0.05% (5 basis points) collected for protocol treasury

### Additional Features
- **Oracle Integration**: Configurable BTC/STX price oracle for derivative settlements
- **Pool Controls**: Owner can pause/unpause pool operations
- **Fee Withdrawal**: Protocol fee collection mechanism for accumulated fees

## Technical Specifications

| Specification | Value |
|---------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| AMM Model | Constant Product (x * y = k) |
| Fee Precision | Basis points (1 bp = 0.01%) |
| Calculation Precision | 1,000,000 (6 decimals) |
| Default Oracle Rate | 1 BTC = 50 STX |

### Token Definitions
- `synthetic-btc`: Fungible token representing synthetic BTC
- `lp-token`: Fungible token for liquidity providers

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Operation restricted to contract owner |
| u101 | err-not-enough-balance | Insufficient token balance |
| u102 | err-invalid-amount | Invalid amount provided |
| u103 | err-pool-empty | Pool has no liquidity |
| u104 | err-slippage-too-high | Output below minimum threshold |
| u105 | err-zero-liquidity | Zero liquidity error |
| u106 | err-deadline-passed | Transaction deadline exceeded |
| u107 | err-insufficient-liquidity | Not enough liquidity for trade |
| u108 | err-transfer-failed | Token transfer failed |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Stacks development environment
- [Node.js](https://nodejs.org/) - For running tests

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-username/StacksSwap.git
cd StacksSwap
```

2. Install dependencies:
```bash
cd StacksSwap_contract
npm install
```

3. Verify the installation:
```bash
clarinet check
```

## Usage Examples

### Initializing the Pool (Owner Only)

Initialize the liquidity pool with initial reserves:

```clarity
(contract-call? .StacksSwap initialize-pool u1000000 u20000)
;; Initializes with 1,000,000 STX and 20,000 sBTC
```

### Adding Liquidity

Add liquidity to the pool and receive LP tokens:

```clarity
(contract-call? .StacksSwap add-liquidity u100000 u1000)
;; Add 100,000 STX (sBTC calculated proportionally)
;; min-lp-tokens: 1000 (slippage protection)
```

### Removing Liquidity

Withdraw your share of the pool:

```clarity
(contract-call? .StacksSwap remove-liquidity u5000 u90000 u1800)
;; Burn 5000 LP tokens
;; min-stx: 90000, min-sbtc: 1800 (slippage protection)
```

### Swapping Tokens

Swap STX for synthetic BTC:

```clarity
(contract-call? .StacksSwap swap-stx-for-sbtc u10000 u195)
;; Swap 10,000 STX for at least 195 sBTC
```

Swap synthetic BTC for STX:

```clarity
(contract-call? .StacksSwap swap-sbtc-for-stx u100 u4800)
;; Swap 100 sBTC for at least 4,800 STX
```

### Opening Derivative Positions

Open a leveraged long position:

```clarity
(contract-call? .StacksSwap open-derivative-position "long" u10000 u5)
;; Position type: "long"
;; Collateral: 10,000 STX
;; Leverage: 5x (position size = 50,000)
```

Open a leveraged short position:

```clarity
(contract-call? .StacksSwap open-derivative-position "short" u10000 u3)
;; Position type: "short"
;; Collateral: 10,000 STX
;; Leverage: 3x
```

### Closing Derivative Positions

```clarity
(contract-call? .StacksSwap close-derivative-position u1)
;; Close position with ID 1
;; Returns PnL, profit status, and amount returned
```

### Reading Pool State

Get current pool reserves:

```clarity
(contract-call? .StacksSwap get-pool-reserves)
;; Returns: { stx-reserve, sbtc-reserve, total-lp-supply }
```

Get a swap quote:

```clarity
(contract-call? .StacksSwap get-swap-quote u10000 true)
;; Get quote for swapping 10,000 STX to sBTC
```

Get user LP position:

```clarity
(contract-call? .StacksSwap get-user-position tx-sender)
;; Returns user's liquidity position details
```

## Contract Functions Documentation

### Public Functions

#### Pool Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `initialize-pool` | `stx-amount`, `sbtc-amount` | Initialize pool with initial liquidity (owner only) |
| `add-liquidity` | `stx-amount`, `min-lp-tokens` | Add liquidity and receive LP tokens |
| `remove-liquidity` | `lp-amount`, `min-stx`, `min-sbtc` | Burn LP tokens and withdraw liquidity |
| `set-pool-active` | `active` | Enable/disable pool operations (owner only) |

#### Swapping

| Function | Parameters | Description |
|----------|------------|-------------|
| `swap-stx-for-sbtc` | `stx-amount`, `min-sbtc-out` | Swap STX for synthetic BTC |
| `swap-sbtc-for-stx` | `sbtc-amount`, `min-stx-out` | Swap synthetic BTC for STX |

#### Derivatives

| Function | Parameters | Description |
|----------|------------|-------------|
| `open-derivative-position` | `position-type`, `collateral`, `leverage` | Open a long or short position |
| `close-derivative-position` | `position-id` | Close an existing position |

#### Administration

| Function | Parameters | Description |
|----------|------------|-------------|
| `mint-sbtc` | `amount` | Mint synthetic BTC (owner only) |
| `update-oracle-price` | `new-price` | Update BTC/STX oracle price (owner only) |
| `withdraw-protocol-fees` | none | Withdraw accumulated protocol fees (owner only) |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-pool-reserves` | none | Pool reserves and LP supply |
| `get-current-price` | none | Current STX/sBTC price from reserves |
| `get-swap-quote` | `input-amount`, `is-stx-to-sbtc` | Expected output for a swap |
| `get-user-position` | `user` | User's liquidity position |
| `get-derivative-position` | `user`, `position-id` | Specific derivative position |
| `get-oracle-price` | none | Current oracle BTC/STX rate |
| `get-accumulated-fees` | none | Accumulated protocol fees |
| `is-pool-active` | none | Pool operational status |
| `get-lp-balance` | `user` | User's LP token balance |
| `get-sbtc-balance` | `user` | User's sBTC balance |

## Deployment Guide

### Local Development

1. Start a local Clarinet console:
```bash
cd StacksSwap_contract
clarinet console
```

2. Deploy and test contracts interactively in the console.

### Testnet Deployment

1. Configure your deployment settings in `settings/Devnet.toml` or `settings/Testnet.toml`.

2. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Deploy to testnet:
```bash
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`.

2. Ensure you have sufficient STX for deployment fees.

3. Generate and apply deployment:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Setup

1. Initialize the pool with initial liquidity:
```clarity
(contract-call? .StacksSwap initialize-pool <stx-amount> <sbtc-amount>)
```

2. Set the oracle price if needed:
```clarity
(contract-call? .StacksSwap update-oracle-price <new-price>)
```

## Testing

Run the test suite:

```bash
cd StacksSwap_contract
npm test
```

Or using Clarinet:

```bash
clarinet test
```

## Security Notes

### Important Considerations

1. **Owner Privileges**: The contract owner has significant control including:
   - Minting synthetic BTC
   - Updating oracle prices
   - Pausing pool operations
   - Withdrawing protocol fees

2. **Oracle Dependency**: Derivative positions rely on an oracle price that is set by the contract owner. This introduces centralization risk.

3. **Slippage Protection**: Always use appropriate `min-out` parameters when swapping or removing liquidity to protect against front-running and price manipulation.

4. **Liquidation Risk**: Derivative positions can be fully liquidated if the price moves 20% against your position. Use appropriate leverage.

5. **Smart Contract Risk**: This contract has not been audited. Use at your own risk.

### Recommendations

- Start with small amounts when interacting with the protocol
- Always set reasonable slippage tolerances
- Monitor derivative positions regularly
- Be aware of the constant product formula and its implications for large trades
- Review transaction details before signing

### Known Limitations

- Oracle price is centrally controlled by contract owner
- No time-weighted average price (TWAP) for derivatives
- Liquidation mechanism is simplified (no partial liquidations)
- No flash loan protection explicitly implemented

## Project Structure

```
StacksSwap/
├── README.md
├── .gitignore
└── StacksSwap_contract/
    ├── Clarinet.toml
    ├── package.json
    ├── tsconfig.json
    ├── vitest.config.js
    ├── contracts/
    │   └── StacksSwap.clar
    ├── settings/
    │   └── [deployment configs]
    └── tests/
        └── [test files]
```

## License

This project is open source. Please review the license file for terms of use.

## Contributing

Contributions are welcome. Please submit issues and pull requests to the project repository.

## Disclaimer

This software is provided "as is" without warranty of any kind. Users should perform their own due diligence before interacting with the smart contracts. The authors are not responsible for any loss of funds.
