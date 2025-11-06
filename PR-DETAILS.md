## Smart Contract Suite for Wildfire Smoke Parametric Insurance

### Overview

This PR introduces four interconnected smart contracts that form a complete parametric insurance system for wildfire smoke exposure events. The system provides automated, transparent coverage for cities affected by downwind smoke from wildfire events.

### Contracts Added

#### 1. **smoke-plume-oracle.clar** (258 lines)
Oracle contract managing authoritative wildfire smoke data feeds.

**Features:**
- Ingests satellite fire radiative power (FRP) from GOES-R/VIIRS
- Tracks plume height measurements from MISR/CALIOP
- Stores HRRR-Smoke modeled PM2.5 concentrations
- Maintains active fire registry with location tracking
- Role-based authorization for oracle operators
- Data freshness validation (24-hour window)

**Key Functions:**
- `submit-fire-data`: Submit satellite-observed fire metrics
- `submit-model-concentration`: Record atmospheric model outputs
- `get-fire-intensity`: Query fire radiative power
- `deactivate-fire`: Mark fires as extinguished

#### 2. **downwind-exposure-index.clar** (315 lines)
Calculates population-weighted smoke exposure using trajectory analysis.

**Features:**
- HYSPLIT/FLEXPART trajectory integration
- Residence time weighting over census grids
- Terrain and meteorological factor adjustments
- EPA AQI severity classification (Good → Hazardous)
- Population density scaling

**Key Functions:**
- `calculate-trajectory-weight`: Compute plume residence time
- `calculate-exposure-index`: Generate population-weighted scores
- `classify-severity`: Map PM2.5 to health categories
- `update-population-grid`: Refresh census data

#### 3. **health-burden-proxy.clar** (364 lines)
Estimates health impacts using dose-response epidemiological curves.

**Features:**
- Configurable dose-response curves for PM2.5 exposure
- Emergency room visit multipliers by concentration tier
- Demographic vulnerability adjustments (children, elderly, pre-existing conditions)
- Historical event calibration system
- Respiratory and cardiovascular impact separation

**Key Functions:**
- `set-dose-response-curve`: Configure ER visit multipliers
- `estimate-health-burden`: Calculate expected health impacts
- `apply-demographic-adjustment`: Apply age/vulnerability factors
- `record-historical-event`: Store actual vs predicted outcomes

#### 4. **smoke-event-payouts.clar** (439 lines)
Policy lifecycle management and automated payout execution.

**Features:**
- Policy creation with customizable trigger parameters
- Multi-condition trigger evaluation (PM2.5 + duration + attribution + location)
- Four-tier payout system (Basic → Extreme) based on severity
- Automated STX transfer execution
- Contract balance management with premium collection

**Key Functions:**
- `create-policy`: Enroll coverage with premium payment
- `register-smoke-event`: Log qualifying smoke episodes
- `evaluate-trigger`: Check if policy conditions are met
- `execute-payout`: Process automated claim payment

### Technical Highlights

- **No cross-contract calls** - Each contract is independently deployable and testable
- **Authorization patterns** - Role-based access control for oracle operators and policy processors
- **Data validation** - Comprehensive input validation with descriptive error codes
- **Type safety** - Consistent use of Clarity's strong typing system
- **Gas optimization** - Efficient map structures and fold operations

### System Architecture

```
┌─────────────────────────┐
│  Smoke Plume Oracle     │
│  (Satellite & Models)   │
└───────────┬─────────────┘
            │
            ↓
┌─────────────────────────┐
│ Downwind Exposure Index │
│ (Trajectory + Pop Grid) │
└───────────┬─────────────┘
            │
            ↓
┌─────────────────────────┐
│  Health Burden Proxy    │
│  (Dose-Response Curves) │
└───────────┬─────────────┘
            │
            ↓
┌─────────────────────────┐
│  Smoke Event Payouts    │
│  (Policy & Claims)      │
└─────────────────────────┘
```

### Testing

All contracts successfully pass `clarinet check` with clean syntax validation. The contracts follow Clarity best practices and include:
- Read-only query functions for external integrations
- Public functions with proper authorization checks
- Private helper functions for internal logic
- Initialization code for default configurations

### Use Cases

1. **Municipal Governments**: Budget protection against smoke emergency costs
2. **Healthcare Systems**: Surge capacity hedging during smoke events
3. **Outdoor Businesses**: Revenue loss coverage for air quality impacts
4. **Individual Residents**: Direct financial support for air filtration and medical needs

### Data Sources Integration

- **NOAA HRRR-Smoke**: 3km resolution smoke forecasts
- **NASA FIRMS**: Real-time fire detection (VIIRS/MODIS)
- **EPA AirNow**: Historical air quality and health correlations
- **US Census**: Gridded population density data
- **NOAA HYSPLIT**: Backward trajectory analysis

### Security Considerations

- **Oracle trust model**: Multi-source validation with confidence thresholds
- **Payout caps**: Maximum limits per policy (10,000 STX)
- **Authorization layers**: Contract owner → processors → operators
- **Immutable audit trail**: Complete on-chain transaction history

### Contract Metrics

| Contract | Lines of Code | Maps | Data Vars | Public Functions |
|----------|---------------|------|-----------|------------------|
| smoke-plume-oracle | 258 | 5 | 3 | 8 |
| downwind-exposure-index | 315 | 5 | 3 | 9 |
| health-burden-proxy | 364 | 5 | 3 | 10 |
| smoke-event-payouts | 439 | 6 | 4 | 10 |
| **Total** | **1,376** | **21** | **13** | **37** |

### Future Enhancements

- Integration with additional atmospheric models (CMAQ, BlueSky)
- Multi-pollutant support (ozone, NO2, particulate speciation)
- Dynamic premium calculation based on historical risk
- Cross-chain oracle integration for data feeds
- Automated policy renewal mechanisms

### Breaking Changes

None - this is the initial implementation.

### Dependencies

- Clarinet >=2.0.0
- Stacks blockchain (Clarity 2.0)

### Deployment Notes

Contracts should be deployed in order:
1. smoke-plume-oracle (data foundation)
2. downwind-exposure-index (exposure calculation)
3. health-burden-proxy (impact estimation)
4. smoke-event-payouts (policy management)

Each contract can be independently upgraded without affecting others due to the no-cross-call architecture.
