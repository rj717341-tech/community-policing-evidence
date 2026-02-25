
## Overview

This smart contract provides a decentralized platform for storing verifiable evidence of community incidents. Each piece of evidence is cryptographically hashed and stored immutably on the blockchain, ensuring transparency and tamper-proof records.

## Core Features

- **Evidence Upload**: Community members can submit incident reports with cryptographic hashes
- **Verification System**: Each evidence submission is assigned a unique ID and timestamp
- **Public Access**: Anyone can verify evidence authenticity by checking the on-chain hash
- **Metadata Storage**: Store incident type, location, and description alongside evidence
- **Status Tracking**: Monitor evidence through review, verified, and disputed states
- **Officer Assignment**: Link evidence to reviewing officers for accountability
- **Chain of Custody**: Track all interactions with evidence submissions
- **Search and Query**: Retrieve evidence by ID, submitter, or status

## Technical Details

### Data Structures

- **Evidence Records**: Hash, submitter, timestamp, status, metadata
- **Custody Logs**: Complete history of evidence handling
- **Officer Registry**: Authorized personnel for evidence review

### Functions

- Submit new evidence with hash proof
- Verify evidence authenticity
- Update evidence status
- Assign reviewing officers
- Query evidence by various parameters
- Retrieve custody chain

## Usage

Deploy the contract to a Stacks blockchain network and interact through supported wallets or CLI tools. Community members can submit evidence, while authorized personnel can review and update status.

## Security

All evidence hashes are immutable once recorded. Only contract owner can assign officers. Status updates are logged for full transparency.
