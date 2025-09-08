# Nebula DEX - Automated Market Maker

Nebula is a decentralized exchange (DEX) built on the Stacks blockchain using Clarity smart contracts. It implements an Automated Market Maker (AMM) protocol that enables users to trade tokens, provide liquidity, and earn rewards through a trustless and permissionless system.

## Overview

Nebula DEX provides a complete AMM solution with the following core capabilities:

- **Liquidity Pools**: Create and manage trading pairs for any token combination
- **Token Swapping**: Trade tokens using the constant product formula (x * y = k)
- **Liquidity Provision**: Add liquidity to earn LP tokens and trading fees
- **Fee Collection**: Automated fee distribution with protocol and LP rewards

## Core Features

### Liquidity Pools

Create decentralized trading pairs for any token combination. Each pool maintains reserves of two tokens and uses the constant product formula to determine exchange rates automatically.

### Token Swapping

Execute trades directly against liquidity pools with:
- 0.3% trading fee for liquidity providers
- Configurable protocol fee (default 0.05%)
- Slippage protection for price stability
- Real-time price quotes

### LP Token Rewards

Liquidity providers receive LP tokens representing their share of the pool and earn:
- Proportional trading fees from all swaps
- LP tokens that can be redeemed for underlying assets
- Automatic compounding of earned fees

### Security Features

- Comprehensive input validation and error handling
- Slippage protection mechanisms
- Authorization controls for admin functions
- Mathematical overflow protection
- Minimum liquidity requirements

## Contract Functions

### Pool Management

**`create-pool`** - Initialize a new trading pair
```clarity
(create-pool token-a token-b)
```

**`get-pool`** - Retrieve pool information and reserves
```clarity
(get-pool token-a token-b)
```

### Liquidity Operations

**`add-liquidity`** - Provide liquidity to earn LP tokens
```clarity
(add-liquidity token-a token-b amount-a amount-b min-a min-b)
```

**`remove-liquidity`** - Withdraw liquidity using LP tokens
```clarity
(remove-liquidity token-a token-b liquidity min-a min-b)
```

**`get-user-lp-balance`** - Check LP token balance
```clarity
(get-user-lp-balance user token-a token-b)
```

### Trading Functions

**`swap-tokens`** - Execute token trades
```clarity
(swap-tokens token-in token-out amount-in min-amount-out)
```

**`get-swap-quote`** - Get price quote before trading
```clarity
(get-swap-quote token-in token-out amount-in)
```

### Administrative Functions

**`set-protocol-fee-rate`** - Adjust protocol fee (owner only)
```clarity
(set-protocol-fee-rate new-rate)
```

**`set-fee-recipient`** - Update fee collection address (owner only)
```clarity
(set-fee-recipient new-recipient)
```

**`collect-protocol-fees`** - Withdraw accumulated fees
```clarity
(collect-protocol-fees token-a token-b)
```

**`get-pool-fees`** - View accumulated fees
```clarity
(get-pool-fees token-a token-b)
```

## Usage Examples

### Creating a New Pool

```clarity
;; Create a trading pair for TOKEN-A and TOKEN-B
(contract-call? .nebula-dex create-pool .token-a .token-b)
```

### Adding Liquidity

```clarity
;; Add 1000 TOKEN-A and 2000 TOKEN-B with 5% slippage tolerance
(contract-call? .nebula-dex add-liquidity 
  .token-a .token-b 
  u1000 u2000 
  u950 u1900)  ;; min amounts (5% slippage)
```

### Token Swapping

```clarity
;; Swap 100 TOKEN-A for TOKEN-B with 2% slippage tolerance
(contract-call? .nebula-dex swap-tokens 
  .token-a .token-b 
  u100 
  u195)  ;; minimum output (2% slippage)
```

### Removing Liquidity

```clarity
;; Remove 500 LP tokens from the pool
(contract-call? .nebula-dex remove-liquidity 
  .token-a .token-b 
  u500 
  u450 u900)  ;; minimum amounts expected
```

## Fee Structure

### Trading Fees
- **LP Fee**: 0.3% of swap amount goes to liquidity providers
- **Protocol Fee**: 0.05% of swap amount goes to protocol (configurable)

### Fee Distribution
- Trading fees are automatically added to pool reserves
- LP token holders earn proportional share of all fees
- Protocol fees are collected separately for development funding

## Mathematical Model

### Constant Product Formula
Nebula uses the proven constant product formula: **x * y = k**

Where:
- x = Reserve of token A
- y = Reserve of token B  
- k = Constant product that must be maintained

### Price Calculation
Token prices are determined by the ratio of reserves:
- Price of A in terms of B = reserve_B / reserve_A
- Price of B in terms of A = reserve_A / reserve_B

### Liquidity Calculation
- **Initial Liquidity**: Uses geometric mean approximation of deposited amounts
- **Additional Liquidity**: Proportional to existing pool shares
- **LP Tokens**: Represent pro-rata ownership of pool assets

## Smart Contract Architecture

### Data Structures

**Pools Map**: Stores pool state including reserves and total supply
```clarity
{
  reserve-a: uint,
  reserve-b: uint, 
  lp-token: principal,
  total-supply: uint,
  fee-to: (optional principal)
}
```

**User LP Balances**: Tracks individual LP token holdings
**Pool Fees**: Accumulates protocol fees for collection

### Security Considerations

- Token addresses are automatically sorted for consistent pool identification
- All mathematical operations include overflow protection
- Slippage parameters prevent front-running attacks
- Admin functions require proper authorization
- Minimum liquidity prevents division by zero attacks

## Integration Guide

### For Developers

1. Deploy the Nebula contract to Stacks blockchain
2. Initialize desired trading pairs using `create-pool`
3. Integrate swap functionality into your application
4. Use read-only functions for price displays and quotes

### For Liquidity Providers

1. Choose a trading pair to provide liquidity
2. Approve token spending for the contract
3. Call `add-liquidity` with desired amounts
4. Receive LP tokens representing your pool share
5. Earn fees automatically from trading activity

### For Traders

1. Use `get-swap-quote` to check expected output
2. Set appropriate slippage tolerance
3. Call `swap-tokens` to execute trades
4. Monitor transaction for completion
