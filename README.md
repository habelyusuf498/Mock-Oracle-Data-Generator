# 🔮 Mock Oracle Data Generator

📚 **Educational Smart Contract for External Input Testing**

A Clarity smart contract that simulates oracle data feeds for testing and educational purposes. Perfect for learning how to work with external data inputs in blockchain applications! 🚀

## 🌟 Features

- 📊 **Multiple Asset Price Feeds** - Support for various cryptocurrency assets
- ⏰ **Timestamp Tracking** - Each price update includes block timestamp
- 🔒 **Access Control** - Admin and authorized updater roles
- 📈 **Price History** - Historical price data storage by block height
- 🎯 **Price Validation** - Configurable min/max price ranges
- 🔄 **Batch Updates** - Update multiple asset prices in one transaction
- 🎭 **Price Simulation** - Simulate market movements with percentage changes
- 🚨 **Staleness Detection** - Check if price data is fresh or outdated

## 🏗️ Architecture

The contract includes several key components:

- **Asset Management** 🏷️ - Add, configure, and manage different assets
- **Price Updates** 💰 - Real-time price feed simulation
- **Access Control** 🔐 - Multi-role permission system
- **Historical Data** 📜 - Track price changes over time
- **Validation Logic** ✅ - Ensure data integrity and ranges

## 🚀 Quick Start

### Adding a New Asset

```clarity
(contract-call? .mock-oracle-data-generator add-asset 
  "ETH"           ;; asset-id
  u200000000000   ;; initial-price (in micro-units)
  u8              ;; decimals
  u50000000000    ;; min-price
  u500000000000   ;; max-price
  u15             ;; volatility-factor
)
```

### Updating Price Data

```clarity
(contract-call? .mock-oracle-data-generator update-price 
  "ETH" 
  u210000000000   ;; new price
)
```

### Reading Current Price

```clarity
(contract-call? .mock-oracle-data-generator get-current-price "ETH")
```

### Batch Price Updates

```clarity
(contract-call? .mock-oracle-data-generator batch-update-prices 
  (list 
    { asset-id: "BTC", price: u4600000000000 }
    { asset-id: "STX", price: u105000000 }
  )
)
```

## 🎮 Simulation Features

### Price Movement Simulation

```clarity
;; Simulate 5% price increase
(contract-call? .mock-oracle-data-generator simulate-price-movement 
  "BTC" 
  u5      ;; 5% movement
  true    ;; increase = true, decrease = false
)
```

### Authorization Management

```clarity
;; Add price updater
(contract-call? .mock-oracle-data-generator add-authorized-updater 
  'SP1EXAMPLE...
)

;; Remove price updater
(contract-call? .mock-oracle-data-generator remove-authorized-updater 
  'SP1EXAMPLE...
)
```

## 📖 Read-Only Functions

| Function | Description | Usage |
|----------|-------------|-------|
| `get-current-price` | Get latest price for asset | Learning price queries 📊 |
| `get-price-with-timestamp` | Get price + metadata | Understanding data freshness ⏰ |
| `is-price-fresh` | Check if price is recent | Staleness validation 🔍 |
| `get-historical-price` | Get price at specific block | Historical analysis 📈 |
| `validate-price-range` | Check price bounds | Input validation ✅ |

## 🔧 Configuration

### Default Assets

The contract comes pre-configured with:

- **STX** 🟡 - Stacks token (6 decimals)
- **BTC** 🟠 - Bitcoin (8 decimals)

### Price Staleness

- Default threshold: 3600 seconds (1 hour) ⏱️
- Configurable by admin 🔧

## 🎯 Educational Use Cases

### 1. **External Data Integration** 🔗
Learn how smart contracts can consume external price feeds and validate data inputs.

### 2. **Oracle Pattern Implementation** 🏛️
Understand the oracle problem and how to implement reliable data feeds.

### 3. **Access Control Testing** 🛡️
Practice implementing multi-role permission systems in Clarity.

### 4. **Data Validation Techniques** ✅
Learn to implement robust input validation and range checking.

### 5. **Historical Data Management** 📚
Understand how to store and query time-series data on-chain.

## 🧪 Testing Scenarios

### Scenario 1: Basic Price Updates
Test standard price feed operations and data retrieval.

### Scenario 2: Permission Testing
Verify that only authorized users can update prices.

### Scenario 3: Staleness Detection
Test price freshness validation under different time conditions.

### Scenario 4: Batch Operations
Validate bulk price updates and error handling.

### Scenario 5: Edge Cases
Test boundary conditions, invalid inputs, and error states.

## 🚨 Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| `u100` | `ERR_UNAUTHORIZED` | Insufficient permissions |
| `u101` | `ERR_INVALID_ASSET` | Asset not recognized |
| `u102` | `ERR_INVALID_PRICE` | Price outside valid range |
| `u103` | `ERR_ASSET_NOT_FOUND` | Asset doesn't exist |
| `u104` | `ERR_INVALID_TIMESTAMP` | Invalid time data |
| `u105` | `ERR_PRICE_TOO_OLD` | Stale price data |

## 🤝 Contributing

This is an educational project! Feel free to:

- Add new features 🛠️
- Improve documentation 📝
- Create test cases 🧪
- Share learning experiences 🎓

## 📄 License

MIT License - Feel free to use for educational purposes! 🎓

## 🔗 Resources

- [Clarity Language Reference](https://docs.stacks.co/clarity) 📖
- [Clarinet Documentation](https://github.com/hirosystems/clarinet) 🛠️
- [Stacks Blockchain](https://stacks.co) 🌐

---

**Happy Learning!** 🎉 Built with ❤️ for the Stacks community
