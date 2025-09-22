# BTCStacksBridge

BTCStacksBridge is a decentralized cross-chain Automated Market Maker (AMM) liquidity pool that enables seamless trading between Bitcoin (via wrapped BTC) and STX tokens on the Stacks blockchain. This project implements a constant product AMM similar to Uniswap V2, with additional cross-chain bridging capabilities.

## Features

- **Automated Market Maker (AMM)**: Constant product formula (x * y = k) for token swaps
- **Liquidity Pools**: Create and manage liquidity pools for token pairs
- **Cross-Chain Bridge**: Facilitate token transfers between Stacks and other blockchains
- **Fee Structure**: 0.3% trading fee on all swaps
- **Slippage Protection**: Minimum output amount guarantees for trades
- **LP Token System**: Liquidity providers receive LP tokens representing their share
- **Bridge Operators**: Authorized operators can complete cross-chain transactions
- **Emergency Controls**: Contract owner can pause bridge operations
- **SIP-010 Compatible**: Follows Stacks token standard

## Technical Specifications

### Smart Contract Details
- **Language**: Clarity (Stacks blockchain)
- **Version**: 1.0.0
- **Clarity Version**: 2
- **Epoch**: 2.5

### Key Constants
- **Minimum Liquidity**: 1,000 units (prevents division by zero)
- **Trading Fee**: 0.3% (3/1000)
- **Fee Distribution**: Fees are added to liquidity reserves

### Data Structures
- **Pools**: Store reserve amounts, total supply, and last update block
- **LP Balances**: Track user liquidity provider token balances
- **Bridge Transactions**: Record cross-chain transfer details and status
- **Bridge Operators**: Authorized principals who can complete bridge transactions

## Installation

### Prerequisites
- Node.js (v16 or higher)
- Clarinet CLI
- Git

### Setup Instructions

1. **Clone the repository**:
   ```bash
   git clone <repository-url>
   cd BTCStacksBridge
   ```

2. **Navigate to contract directory**:
   ```bash
   cd BTCStacksBridge_contract
   ```

3. **Install dependencies**:
   ```bash
   npm install
   ```

4. **Run tests**:
   ```bash
   npm test
   ```

5. **Run tests with coverage**:
   ```bash
   npm run test:report
   ```

6. **Watch mode for development**:
   ```bash
   npm run test:watch
   ```

## Usage Examples

### Pool Management

#### Create a New Pool
```clarity
(contract-call? .BTCStacksBridge create-pool
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.wrapped-bitcoin  ; token-a
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.stx-token        ; token-b
  u1000000                                                        ; amount-a (10 wBTC)
  u500000000000                                                   ; amount-b (500 STX)
)
```

#### Add Liquidity
```clarity
(contract-call? .BTCStacksBridge add-liquidity
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.wrapped-bitcoin  ; token-a
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.stx-token        ; token-b
  u100000                                                         ; amount-a (1 wBTC)
  u50000000000                                                    ; amount-b (50 STX)
  u10000                                                          ; min-lp-tokens
)
```

#### Remove Liquidity
```clarity
(contract-call? .BTCStacksBridge remove-liquidity
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.wrapped-bitcoin  ; token-a
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.stx-token        ; token-b
  u5000                                                           ; lp-tokens
  u50000                                                          ; min-amount-a
  u25000000000                                                    ; min-amount-b
)
```

### Token Swapping

#### Swap Tokens
```clarity
(contract-call? .BTCStacksBridge swap-exact-tokens-for-tokens
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.wrapped-bitcoin  ; token-in
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.stx-token        ; token-out
  u10000                                                          ; amount-in (0.1 wBTC)
  u4000000000                                                     ; min-amount-out (40 STX minimum)
)
```

### Cross-Chain Bridge

#### Initiate Bridge Transaction
```clarity
(contract-call? .BTCStacksBridge initiate-bridge
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.wrapped-bitcoin  ; token
  u100000                                                         ; amount (1 wBTC)
  "bitcoin"                                                       ; to-chain
  'SP1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE               ; recipient
)
```

#### Complete Bridge Transaction (Operators Only)
```clarity
(contract-call? .BTCStacksBridge complete-bridge u1)  ; bridge-tx-id
```

### Read-Only Functions

#### Get Pool Information
```clarity
(contract-call? .BTCStacksBridge get-pool
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.wrapped-bitcoin
  'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR.stx-token
)
```

#### Preview Swap Output
```clarity
(contract-call? .BTCStacksBridge get-amount-out-preview
  u10000      ; amount-in
  u1000000    ; reserve-in
  u500000000000  ; reserve-out
)
```

## Contract Functions Documentation

### Pool Management Functions

| Function | Description | Parameters | Returns |
|----------|-------------|------------|---------|
| `create-pool` | Creates a new liquidity pool | token-a, token-b, amount-a, amount-b | Initial LP tokens |
| `add-liquidity` | Adds liquidity to existing pool | token-a, token-b, amount-a, amount-b, min-lp-tokens | LP tokens minted |
| `remove-liquidity` | Removes liquidity from pool | token-a, token-b, lp-tokens, min-amount-a, min-amount-b | Amounts returned |

### Trading Functions

| Function | Description | Parameters | Returns |
|----------|-------------|------------|---------|
| `swap-exact-tokens-for-tokens` | Swaps exact input for output tokens | token-in, token-out, amount-in, min-amount-out | Amount out |

### Bridge Functions

| Function | Description | Parameters | Returns |
|----------|-------------|------------|---------|
| `initiate-bridge` | Starts cross-chain transfer | token, amount, to-chain, recipient | Bridge transaction ID |
| `complete-bridge` | Completes bridge transaction | bridge-tx-id | Success boolean |

### Administrative Functions

| Function | Description | Parameters | Access |
|----------|-------------|------------|--------|
| `set-bridge-paused` | Pause/unpause bridge | paused | Owner only |
| `add-bridge-operator` | Add authorized operator | operator | Owner only |
| `remove-bridge-operator` | Remove operator | operator | Owner only |
| `transfer-ownership` | Transfer contract ownership | new-owner | Owner only |

### Read-Only Functions

| Function | Description | Parameters | Returns |
|----------|-------------|------------|---------|
| `get-pool` | Get pool information | token-a, token-b | Pool data |
| `get-lp-balance` | Get user LP balance | token-a, token-b, user | LP token balance |
| `get-amount-out-preview` | Preview swap output | amount-in, reserve-in, reserve-out | Amount out |
| `is-authorized-operator` | Check operator status | user | Boolean |
| `get-bridge-transaction` | Get bridge tx details | bridge-tx-id | Transaction data |
| `is-bridge-paused` | Check bridge status | none | Boolean |

## Deployment Guide

### Testnet Deployment

1. **Configure Clarinet for testnet**:
   ```bash
   clarinet integrate
   ```

2. **Deploy to testnet**:
   ```bash
   clarinet deploy --testnet
   ```

3. **Verify deployment**:
   ```bash
   clarinet console --testnet
   ```

### Mainnet Deployment

1. **Update mainnet configuration** in `settings/Mainnet.toml`

2. **Deploy to mainnet**:
   ```bash
   clarinet deploy --mainnet
   ```

3. **Initialize contract**:
   - Set up initial bridge operators
   - Configure any required token approvals
   - Test with small amounts first

### Post-Deployment Setup

1. **Add Bridge Operators**:
   ```clarity
   (contract-call? .BTCStacksBridge add-bridge-operator 'SP...)
   ```

2. **Create Initial Pools**:
   ```clarity
   (contract-call? .BTCStacksBridge create-pool ...)
   ```

3. **Fund Initial Liquidity**:
   ```clarity
   (contract-call? .BTCStacksBridge add-liquidity ...)
   ```

## Security Notes

### Security Features
- **Access Control**: Owner-only functions for critical operations
- **Input Validation**: All functions validate input parameters
- **Slippage Protection**: Minimum output amounts prevent sandwich attacks
- **Pause Mechanism**: Emergency stop for bridge operations
- **Operator Authorization**: Only authorized operators can complete bridge transactions

### Security Considerations
- **Smart Contract Risk**: Contract code should be audited before mainnet deployment
- **Bridge Risk**: Cross-chain operations involve additional trust assumptions
- **Impermanent Loss**: Liquidity providers may experience impermanent loss
- **Front-Running**: MEV protection mechanisms should be considered
- **Oracle Risk**: Price feeds (if added) introduce oracle dependencies

### Best Practices
- Always use slippage protection when trading
- Verify transaction details before signing
- Start with small amounts when testing
- Keep private keys secure
- Monitor for unusual bridge activity
- Regular security audits recommended

### Known Limitations
- Square root calculation uses approximation for large numbers
- No flash loan protection currently implemented
- Bridge completion requires trusted operators
- No automatic price oracles (relies on AMM pricing)

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

This project is released under the ISC License.

## Support

For questions, issues, or contributions, please open an issue on the project repository.