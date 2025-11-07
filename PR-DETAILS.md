## Overview

Implements a dual-contract system for tracking estimation accuracy and automatically calibrating future time forecasts based on historical performance data.

## Changes Made

### Contracts Implemented

#### 1. estimate-vs-actual-analyzer.clar (272 lines)
- Records task estimates vs actual completion times
- Calculates bias ratios and accuracy scores
- Aggregates statistics by task type, user, and category
- Tracks estimation patterns across different work classifications
- Provides read-only functions for querying historical performance

**Key Features:**
- Task recording with categorization
- Automatic bias calculation: `(actual - estimated) / estimated * 100`
- User-specific accuracy ratings
- Task type performance aggregation
- Category-based performance tracking

#### 2. forecast-adjuster.clar (387 lines)
- Applies learned bias corrections to new estimates
- Generates confidence intervals based on historical variance
- Manages user-specific adjustment preferences
- Verifies forecast accuracy after task completion
- Calculates reliability scores based on sample size

**Key Features:**
- Bias-adjusted estimate calculations
- Confidence band generation (lower/upper bounds)
- User preference management (personal vs global bias)
- Post-completion verification tracking
- Reliability scoring based on data sample size

### Data Flow

```
User completes task → estimate-vs-actual-analyzer
                      ↓
                   Calculates bias & accuracy
                      ↓
                   Updates statistics
                      ↓
forecast-adjuster ← Reads bias factors
                      ↓
                   Applies corrections to new estimates
                      ↓
                   Returns adjusted forecast with confidence bands
```

## Technical Details

### estimate-vs-actual-analyzer

**Data Maps:**
- `tasks` - Individual task records with timestamps
- `task-type-stats` - Aggregated metrics per task type
- `user-stats` - Per-user accuracy tracking
- `category-performance` - Category-level insights

**Public Functions:**
- `record-task` - Log completed task with estimate and actual time
- `get-task` - Retrieve task details by ID
- `get-user-stats` - Query user performance metrics
- `get-task-type-stats` - Get task type aggregates
- `get-system-stats` - System-wide statistics
- `update-category-stats` - Admin function for category updates

### forecast-adjuster

**Data Maps:**
- `adjustments` - Individual adjustment records
- `adjustment-factors` - Bias factors per task type
- `user-adjustments` - User preferences and accuracy
- `verification-history` - Post-completion verification data

**Public Functions:**
- `set-adjustment-factor` - Configure bias correction parameters
- `get-adjusted-estimate` - Generate calibrated estimate with bounds
- `verify-adjustment` - Confirm accuracy after task completion
- `set-user-preferences` - Configure personal adjustment settings

**Read-Only Functions:**
- `get-adjustment-factor` - Query task type correction factors
- `get-user-accuracy-rate` - Calculate user forecast success rate
- `get-recommended-estimate` - Multi-factor estimate recommendation

## Testing

Both contracts pass `clarinet check` with only standard warnings about unchecked data (expected for public function parameters).

```bash
✔ 2 contracts checked
! 8 warnings detected (standard unchecked data warnings)
```

## Configuration Files

- **Clarinet.toml** - Updated with both contract definitions
- **package.json** - Testing dependencies configured
- **tsconfig.json** - TypeScript configuration for tests

## Use Cases

1. **Personal Calibration**: Developers track their own estimation accuracy
2. **Team Planning**: Shared data improves sprint planning accuracy
3. **Project Forecasting**: Historical bias informs realistic timelines
4. **Process Improvement**: Identify systematic estimation errors

## Integration Example

```clarity
;; Record completed task
(contract-call? .estimate-vs-actual-analyzer record-task 
  "feature-development" 
  u8  ;; estimated 8 hours
  u12 ;; actual 12 hours
  "backend")

;; Set adjustment factor based on analysis
(contract-call? .forecast-adjuster set-adjustment-factor 
  "feature-development" 
  25  ;; 25% positive bias (underestimate)
  u15 ;; 15% variance
  u20) ;; 20 samples

;; Get adjusted estimate for new task
(contract-call? .forecast-adjuster get-adjusted-estimate 
  "feature-development" 
  u8) ;; estimates 8 hours, will adjust to ~10 hours
```

## Future Enhancements

- Machine learning-based pattern recognition
- Time-series trend analysis
- Team vs individual calibration comparison
- Integration with project management tools
- Advanced statistical modeling for confidence intervals

## Notes

- No cross-contract calls (contracts are independent)
- All calculations use integer math to avoid precision loss
- Reliability scoring improves with more data samples
- User preferences allow personal vs global adjustment strategies
