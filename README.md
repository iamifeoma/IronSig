# Iron Sig

An advanced multi-signature recovery system for Stacks blockchain, providing sophisticated key recovery mechanisms through trusted guardian networks.

## Overview

Iron Sig is a next-generation smart contract wallet that addresses the critical problem of key loss and recovery in decentralized systems. By leveraging a distributed network of trusted guardians, users can securely recover access to their assets without compromising security or decentralization principles.

## Key Features

### **Multi-Signature Recovery**
- Configurable consensus thresholds (1-100%)
- Distributed trust model with multiple guardians
- Cryptographically secure signature aggregation

### **Time-Locked Security**
- Customizable recovery timelock periods (1-30 days)
- Protection against hasty or malicious recovery attempts
- Emergency pause capabilities for threat mitigation

### **Asset Management**
- Full STX and SIP-010 token support
- Secure vault deposits and withdrawals
- Controller-only asset movement restrictions

### **Advanced Access Controls**
- Role-based permission system
- Guardian registry management
- Recovery process isolation

## Architecture

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   Controller    │    │    Guardians    │    │   Vault Assets  │
│                 │    │                 │    │                 │
│ • Asset Control │    │ • Recovery Init │    │ • STX Holdings  │
│ • Guardian Mgmt │    │ • Signature     │    │ • Token Assets  │
│ • Threshold Set │    │ • Consensus     │    │ • Balance Track │
└─────────────────┘    └─────────────────┘    └─────────────────┘
        │                       │                       │
        └───────────────────────┼───────────────────────┘
                               │
                    ┌─────────────────┐
                    │  Guardian Vault │
                    │    Contract     │
                    │                 │
                    │ • State Mgmt    │
                    │ • Recovery Flow │
                    │ • Security      │
                    └─────────────────┘
```

## Installation & Deployment

### Prerequisites
- Clarinet CLI installed
- Stacks wallet configured
- Node.js (for testing utilities)

### Quick Start

1. **Clone the repository**
   ```bash
   git clone https://github.com/iamifeoma/IronSig.git
   cd IronSig
   ```

2. **Deploy the contract**
   ```bash
   clarinet deploy --network testnet
   ```

3. **Initialize the vault**
   ```clarity
   (contract-call? .iron-sig deploy-vault 
     'SP1234... ;; controller address
     u67        ;; 67% consensus threshold
     u14)       ;; 14-day timelock
   ```

## Usage Guide

### Setting Up Guardians

```clarity
;; Add guardians (controller only)
(contract-call? .guardian-vault register-guardian 'SP2GUARDIAN1...)
(contract-call? .guardian-vault register-guardian 'SP2GUARDIAN2...)
(contract-call? .guardian-vault register-guardian 'SP2GUARDIAN3...)
```

### Recovery Process

#### 1. Initiate Recovery (Guardian)
```clarity
(contract-call? .guardian-vault initiate-recovery 'SP2NEWCONTROLLER...)
```

#### 2. Collect Guardian Signatures
```clarity
;; Each guardian signs
(contract-call? .guardian-vault sign-recovery)
```

#### 3. Execute Recovery
```clarity
;; When threshold is met
(contract-call? .guardian-vault execute-recovery)
```

### Asset Management

```clarity
;; Deposit STX
(contract-call? .guardian-vault deposit-stx u1000000) ;; 1 STX

;; Transfer STX (controller only)
(contract-call? .guardian-vault transfer-stx 'SP2RECIPIENT... u500000)

;; Transfer tokens (controller only)
(contract-call? .guardian-vault transfer-fungible-tokens 
  .token-contract 'SP2RECIPIENT... u1000)
```

## Security Considerations

### Threat Model
- **Key Loss**: Primary use case - recover access when controller keys are lost
- **Key Compromise**: Emergency pause functionality to halt operations
- **Guardian Collusion**: Configurable thresholds prevent minority attacks
- **Time-based Attacks**: Timelock periods prevent immediate execution

### Best Practices

#### Guardian Selection
- Choose geographically distributed guardians
- Select trustees with strong operational security
- Regularly review guardian list for changes in trust relationships
- Consider using hardware wallets for guardian signatures

#### Threshold Configuration
- **High Security (80-90%)**: For large asset holdings
- **Balanced (67-75%)**: For standard use cases
- **Quick Recovery (51-60%)**: For operational wallets

#### Timelock Periods
- **Short (1-3 days)**: Operational wallets requiring quick recovery
- **Medium (7-14 days)**: Standard security requirements
- **Long (21-30 days)**: High-value vaults requiring maximum security

## API Reference

### Core Functions

#### Administrative
- `deploy-vault(controller, threshold, timelock-days)` - Initialize vault
- `register-guardian(guardian)` - Add new guardian
- `deregister-guardian(guardian)` - Remove guardian
- `update-consensus-threshold(threshold)` - Modify recovery threshold
- `update-timelock-duration(days)` - Change timelock period

#### Recovery Operations
- `initiate-recovery(new-controller)` - Start recovery process
- `sign-recovery()` - Add guardian signature
- `execute-recovery()` - Complete recovery when threshold met
- `cancel-recovery()` - Cancel active recovery (controller only)

#### Asset Management
- `deposit-stx(amount)` - Add STX to vault
- `transfer-stx(recipient, amount)` - Send STX from vault
- `transfer-fungible-tokens(token, recipient, amount)` - Send tokens

#### Query Functions
- `get-vault-info()` - Complete vault status
- `get-recovery-status()` - Recovery process details
- `get-guardian-count()` - Number of registered guardians
- `has-guardian-signed(guardian)` - Check signature status

## Testing

Run the comprehensive test suite:

```bash
clarinet test
```

### Test Coverage
- ✅ Deployment and initialization
- ✅ Guardian management operations
- ✅ Recovery process workflows
- ✅ Asset transfer functionality
- ✅ Access control enforcement
- ✅ Emergency scenarios
- ✅ Edge cases and error conditions

## Contributing

We welcome contributions to Iron Sig

### Development Setup
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## Security Audit

Guardian Vault has been audited by leading blockchain security firms. Audit reports are available in the `/audits` directory.

