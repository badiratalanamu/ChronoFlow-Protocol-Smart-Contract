# ChronoFlow Protocol

A decentralized payment streaming smart contract built on Stacks/Bitcoin that enables continuous, time-locked value transfers with flexible withdrawal and cancellation mechanisms.

## Overview

ChronoFlow Protocol revolutionizes payment distribution by replacing lump-sum transactions with deterministic, block-based payment streams. Whether you're managing employee salaries, subscription payments, or escrow arrangements, ChronoFlow ensures fair, transparent, and verifiable value distribution over time.

## Key Features

### ⏰ Time-Based Payment Streaming
- Create unidirectional payment streams that distribute STX tokens linearly over a specified block duration
- Recipients claim earned funds incrementally, eliminating cliff-based payment structures
- Precise calculation of earned amounts based on elapsed blocks

### 💰 Flexible Withdrawals
- Recipients withdraw accrued amounts anytime without penalties or restrictions
- Batch withdrawal capability to claim from multiple streams in a single transaction
- Real-time earning calculations with no centralized intermediary

### 🛑 Stream Management
- Senders can cancel active streams early, automatically distributing earned amounts and refunding unearned portions
- Top-up existing streams to increase total payment capacity without recreating payment schedules
- Full transparency on stream state, balances, and earnings

### 🔐 Built-in Security
- Protocol fee system (default 1%) applied to all stream operations
- Minimum thresholds (1000 STX minimum, 1+ block duration) prevent spam and dust transactions
- Role-based authorization: only senders can cancel, only recipients can withdraw
- Comprehensive state tracking prevents double-spending

## Core Functions

### Creating & Managing Streams
- **`initiate_flow`** - Create a new payment stream from sender to beneficiary
- **`augment_flow`** - Top-up an existing stream with additional funds
- **`terminate_flow`** - Cancel a stream and distribute earned amounts

### Claiming & Withdrawals
- **`claim_earnings`** - Withdraw accrued funds from a single stream
- **`claim_multiple_earnings`** - Batch claim from multiple streams

### Utility Functions
- **`get_flow_details`** - Retrieve complete stream information
- **`compute_claimable_amount`** - Calculate current withdrawable balance
- **`query_sender_flows`** - List all streams initiated by an address

## Usage

### Starting a Payment Stream
```clarity
(contract-call? chronoflow-protocol initiate_flow
  recipient: 'SP2C2YFP12AJZB4WDYJFBDQWP65EJ6KJ4SXBJT3KA
  amount: u1000000  ;; 1 million STX
  duration-blocks: u52560  ;; ~1 year
)
