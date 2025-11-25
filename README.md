# Wrapped STX Token Bridge (wSTX)

A decentralized cross-chain bridge protocol for wrapping and unwrapping Stacks tokens across multiple blockchain networks.

## Overview

The Wrapped STX Token Bridge enables seamless asset transfer between Stacks and other blockchain ecosystems. The protocol uses a guardian-based validation system to ensure secure cross-chain transactions.

## Features

- **Cross-Chain Wrapping**: Lock tokens on one chain and mint wrapped versions on another
- **Guardian System**: Multi-signature validation for enhanced security
- **Replay Protection**: Prevents duplicate transaction processing
- **Pausable Operations**: Emergency stop mechanism for security incidents
- **SIP-010 Compliant**: Full compatibility with Stacks token standards

## Key Functions

### User Operations
- `wrap-tokens`: Burn tokens and initiate cross-chain transfer
- `transfer`: Standard token transfer functionality
- `get-balance`: Query account balance

### Guardian Operations
- `mint-wrapped`: Process incoming cross-chain deposits
- `add-guardian`: Register new bridge guardians (admin only)
- `remove-guardian`: Revoke guardian privileges (admin only)

### Administrative
- `toggle-bridge`: Pause/resume bridge operations
- `set-token-uri`: Update token metadata

## Security Model

The bridge employs a guardian-based consensus mechanism where authorized validators must approve all mint operations. Each cross-chain transaction is tracked with unique identifiers to prevent replay attacks.

## Token Economics

- **Total Supply**: 21,000,000 wSTX
- **Decimals**: 6
- **Initial Mint**: 10,500,000 wSTX

## Integration

```clarity
;; Wrap tokens for cross-chain transfer
(contract-call? .wrapped-stx-bridge wrap-tokens 
  u1000000 ;; amount
  u1 ;; destination chain ID
  0x1234... ;; destination address
)