STRYCAP | Sports Asset Intelligence
Sports finance research, franchise valuation, transaction intelligence and portfolio risk analytics.

Live deployment
Overview
STRYCAP is an independent financial analytics platform designed to support research into privately owned sports franchises. Unlike publicly traded equities, sports assets do not have continuously observable market prices. STRYCAP addresses this information gap by combining historical transaction data, comparable valuations, scenario modelling and portfolio risk analysis in one research workspace.

The project draws on concepts from investment banking, private equity and quantitative finance, applying them to the sports asset market.
Core capabilities
Module	Capability
Deal Intelligence	Log acquisition and minority-stake transactions; compare reported prices and calculate implied equity values.
Asset Screener & Watchlist	Research and filter franchise profiles by league, revenue, reference valuation and financial characteristics.
Comparables & Market Trends	Analyze corroborated transaction multiples, medians and percentile ranges; track historical deal pricing.
Valuation Lab	Model equity/revenue, EV/EBITDA and discounted cash flow (DCF) valuations.
Scenario Lab	Estimate bear, base and bull case exit values, annualized returns and multiples of invested capital (MOIC).
Portfolio Analytics	Construct hypothetical portfolios and measure concentration by league, region and currency exposure.
Risk Engine	Stress test revenue and exit multiples; simulate exit-value distributions with seeded Monte Carlo analysis.
Calls & Track Record	Record timestamped valuation calls and compare resolved estimates against a baseline.
Historical Backtest	Replay earlier transactions using only previously dated comparable deals.
Research Monitor	Organize manually sourced financial news and research links.
Financial methodology
Precedent transaction analysis
STRYCAP estimates total equity value from disclosed or reported partial-stake prices:
- Implied equity value = transaction price / stake acquired (as a decimal)
- Equity/revenue multiple = implied equity value / annual revenue
- Estimated stake value = comparable multiple × annual revenue × stake fraction
The existing Evaluate workflow uses the median comparable multiple and the 25th–75th percentile range. A user-selected premium or discount adjusts the estimate. With fewer than three same-league observations, the original methodology can fall back to a broader set of comparables.

Two reported prices agreeing within 2% are treated as corroborated under the platform's current rule. Agreement is not proof that the prices were independently sourced or officially disclosed. The extended comparison and backtest modules restrict their eligible records to equity sale and stake transactions.
Discounted cash flow and enterprise value
The DCF model projects annual unlevered free cash flow and discounts forecast cash flows and a perpetual-growth terminal value to present value. The valuation lab also supports EV/EBITDA multiples.
- Equity value = enterprise value − net debt
- Stake value = equity value × ownership percentage
Revenue multiples are treated as equity/revenue ratios rather than EV/revenue multiples, preventing a direct conflation of enterprise and equity value.
Portfolio risk
The scenario engine models revenue growth, exit multiples and the investment holding period. MOIC and annualized return assume one initial investment and one exit, excluding interim distributions, fees and taxes.

The Monte Carlo engine uses assumed annual log-value volatility, a common risk factor and independent asset shocks to simulate up to 20,000 possible exit values. It reports percentiles, downside relative to invested capital and stress-case outcomes. A fixed random seed makes scenario runs reproducible. These inputs are assumptions, not statistically calibrated forecasts.
Research accountability
The original call ledger uses timestamped predictions and SHA-256 hash fingerprints linked to prior records. Resolved calls can be evaluated against a baseline using error and range-hit metrics. The historical replay is separate from the prospective call ledger and excludes transactions announced on or after each test transaction's date.
Technology stack
- Frontend: HTML5, CSS3 and vanilla JavaScript
- Backend: Supabase (PostgreSQL, authentication and RPC functions)
- Local workspace: Browser local storage for manual profiles, watchlists, research notes and hypothetical portfolios
- Hosting: Netlify
- Version control: Git and GitHub
- Integrity mechanism: SHA-256 hash-chain verification
The frontend is delivered as a single index.html file. Existing authenticated transaction and prediction workflows use Supabase; newer research and scenario modules can run locally without additional backend tables. Backend permissions and database policies must be maintained separately.
Getting started
1. Clone or download this repository.
2. Serve index.html through a local static web server or deploy it to Netlify.
3. Open the valuation, scenario and portfolio modules to explore hypothetical inputs.
4. Sign in with an authorized account to use the existing member or admin workflows.
For example, from the repository root:
python3 -m http.server 8000
Then visit http://localhost:8000. The authenticated workflows require the configured Supabase project, appropriate database permissions and its existing RPC functions. Never expose a service-role key in browser code.
Limitations and future development
- Transaction prices and financial data can be incomplete, estimated or inconsistently disclosed.
- Revenue multiples alone do not capture profitability, debt, stadium ownership, league rules, brand value or growth prospects.
- Historical comparisons can be affected by transaction selection, differing valuation dates and incomplete point-in-time financial data.
- News collection is manual; market trends reflect observed historical transactions rather than a live or investable index.
- Local research workspaces are not cloud-synced.
- Scenario and simulation outputs depend on user assumptions; they do not establish predictive accuracy.
Future development will prioritize a larger source-documented transaction dataset, additional financial disclosures, automated news ingestion, cloud-synced workspaces and more rigorously calibrated risk models.
About the project
Developed by Jinay Shah, Management Information Systems student at Temple University's Fox School of Business, as an independent project combining financial research, applied statistics and software development.

STRYCAP is an educational research platform. Its estimates are not investment recommendations, and no real investment execution is supported.
