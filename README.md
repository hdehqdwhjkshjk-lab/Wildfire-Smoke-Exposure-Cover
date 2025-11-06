# Wildfire-Smoke-Exposure-Cover

## Overview

Wildfire-Smoke-Exposure-Cover is a parametric insurance cover system designed to provide automated protection against smoke-driven PM2.5 (particulate matter) episodes in downwind cities. This blockchain-based solution leverages satellite data, atmospheric modeling, and health impact proxies to deliver transparent, automated payouts when wildfire smoke significantly impacts air quality in covered areas.

## Problem Statement

Wildfires produce massive smoke plumes that can travel hundreds of miles, severely degrading air quality in cities far from the fire source. These smoke episodes cause:

- Dangerous spikes in PM2.5 concentrations
- Increased emergency room visits and respiratory issues
- Economic disruption from outdoor activity restrictions
- Uncertain insurance coverage and delayed claims processing

Traditional insurance struggles with smoke exposure due to attribution challenges, delayed assessments, and subjective claims processes.

## Solution

This parametric cover system provides automated, transparent protection through four interconnected smart contracts:

1. **Smoke Plume Oracle**: Ingests real-time satellite fire radiative power (FRP), plume height data, and HRRR-Smoke modeled concentrations
2. **Downwind Exposure Index**: Calculates trajectory-weighted exposure over population grids using residence time analysis
3. **Health Burden Proxy**: Estimates health impacts using dose-response curves from historical ER visit data
4. **Smoke Event Payouts**: Triggers automated payouts based on sustained PM2.5 exceedance with plume attribution

## Key Features

- **Automated Triggers**: No claim filing required - payouts trigger automatically when conditions are met
- **Transparent Data**: All inputs sourced from verifiable satellite and atmospheric model data
- **Attribution-Based**: Distinguishes wildfire smoke from other PM2.5 sources
- **Population-Weighted**: Exposure calculations account for affected population density
- **Health-Focused**: Metrics tied to real health impact proxies
- **Blockchain-Verified**: Immutable record of data, calculations, and payouts

## Technical Architecture

### Smart Contracts

#### 1. Smoke Plume Oracle
Manages authoritative data feeds for wildfire smoke events:
- Fire radiative power (FRP) measurements from GOES-R/VIIRS satellites
- Plume height estimates from MISR or CALIOP
- HRRR-Smoke model output for PM2.5 concentrations
- Temporal and spatial resolution management
- Data quality flags and confidence intervals

#### 2. Downwind Exposure Index
Calculates population-weighted smoke exposure:
- Trajectory analysis from HYSPLIT or FLEXPART models
- Residence time weighting over census grids
- Integration of terrain and meteorological factors
- Temporal aggregation (hourly to daily metrics)
- Exposure severity classification

#### 3. Health Burden Proxy
Estimates health impacts from exposure:
- Dose-response relationships from EPA AirNow data
- Emergency room visit multipliers by demographic
- Historical baseline comparisons
- Sensitivity thresholds (Good/Moderate/Unhealthy/Hazardous)
- Vulnerable population adjustments

#### 4. Smoke Event Payouts
Manages policy lifecycle and payout execution:
- Policy enrollment with coverage parameters
- Multi-condition trigger evaluation
- Sustained exceedance requirements (e.g., 3+ hours above threshold)
- Automated STX payout calculations
- Claims history and policy state tracking

## Data Sources

- **Satellite Data**: GOES-R, VIIRS, MODIS fire detection
- **Plume Modeling**: HRRR-Smoke, CMAQ, BlueSky
- **Trajectory Models**: HYSPLIT, FLEXPART
- **Population Data**: US Census Bureau gridded population
- **Health Data**: CDC WONDER, EPA AirNow historical correlations

## Use Cases

### Municipal Governments
Protect city budgets against smoke-related emergency response costs and lost revenue from event cancellations.

### Healthcare Systems
Hedge against surge capacity needs during major smoke events.

### Businesses
Cover revenue loss from outdoor operations (restaurants, tourism, construction) during air quality emergencies.

### Individual Residents
Receive immediate funds for air filtration, temporary relocation, or medical needs during severe smoke episodes.

## Coverage Parameters

- **Geographic Coverage**: Customizable by city/county/region
- **Trigger Thresholds**: Typically PM2.5 > 35.5 μg/m³ (Unhealthy for Sensitive Groups)
- **Duration Requirements**: 3+ consecutive hours or 6+ hours in 24-hour period
- **Attribution Confidence**: Minimum 70% wildfire contribution to PM2.5
- **Payout Structure**: Tiered based on severity and duration
- **Coverage Period**: Typically aligned with wildfire season (May-October)

## Getting Started

### Prerequisites
- Clarinet CLI
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/hdehqdwhjkshjk-lab/Wildfire-Smoke-Exposure-Cover.git
cd Wildfire-Smoke-Exposure-Cover

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Development

```bash
# Create a new contract
clarinet contract new <contract-name>

# Run Clarinet console
clarinet console

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Interfaces

### Smoke Plume Oracle
- `submit-fire-data`: Oracle operators submit FRP and plume data
- `submit-model-concentration`: Submit HRRR-Smoke PM2.5 forecasts
- `get-fire-intensity`: Query current fire radiative power
- `get-smoke-concentration`: Retrieve modeled PM2.5 for location/time

### Downwind Exposure Index
- `calculate-trajectory-weight`: Compute exposure from trajectory data
- `update-population-grid`: Refresh census grid data
- `get-exposure-index`: Calculate population-weighted exposure score
- `classify-exposure-severity`: Categorize exposure level

### Health Burden Proxy
- `set-dose-response-curve`: Configure ER visit multipliers
- `estimate-health-burden`: Calculate expected health impact
- `get-baseline-rate`: Retrieve normal ER visit rates
- `apply-demographic-adjustment`: Adjust for vulnerable populations

### Smoke Event Payouts
- `create-policy`: Enroll new coverage policy
- `evaluate-trigger`: Check if payout conditions are met
- `execute-payout`: Process automated claim payment
- `get-policy-status`: Query policy state and history

## Testing

Comprehensive test coverage includes:
- Unit tests for each contract function
- Integration tests across contract interactions
- Scenario testing with historical smoke event data
- Edge case validation (data gaps, borderline triggers)
- Gas cost optimization verification

## Security Considerations

- **Oracle Trust**: Multi-source data validation and outlier detection
- **Payout Caps**: Maximum limits to prevent contract drainage
- **Time Locks**: Prevent rapid policy changes or withdrawals
- **Authorization**: Role-based access for oracle operators and administrators
- **Audit Trail**: Complete on-chain record of all data submissions and payouts

## Roadmap

- **Phase 1**: Core contract development and testnet deployment
- **Phase 2**: Historical smoke event backtesting and calibration
- **Phase 3**: Oracle integration with real satellite and model feeds
- **Phase 4**: Pilot program with municipal partners
- **Phase 5**: Mainnet launch with multiple coverage regions
- **Phase 6**: Expansion to other air quality hazards (dust, industrial)

## Contributing

We welcome contributions! Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet check`
5. Submit a pull request with clear description

## License

MIT License - see LICENSE file for details

## Contact

For questions, partnership inquiries, or oracle data provider applications, please open an issue on GitHub.

## Acknowledgments

- NOAA HRRR-Smoke model team
- NASA satellite fire detection programs
- EPA AirNow air quality monitoring network
- Climate impact research community

---

**Disclaimer**: This is a parametric insurance product. Payouts are based solely on measured parameters and may not correspond to actual losses incurred. Always maintain traditional insurance and risk management practices.
