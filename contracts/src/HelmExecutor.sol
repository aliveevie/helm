// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {HelmPolicyRegistry} from "./HelmPolicyRegistry.sol";
import {HelmCircuitBreaker} from "./HelmCircuitBreaker.sol";
import {PolicyLib, RiskPolicy} from "./libs/PolicyLib.sol";
import {IHelmVenueAdapter} from "./interfaces/IHelmVenueAdapter.sol";
import {IBorrowerOperations} from "./interfaces/IBorrowerOperations.sol";
import {ITroveManager} from "./interfaces/ITroveManager.sol";
import {IPriceFeed} from "./interfaces/IPriceFeed.sol";

/// @title HelmExecutor
/// @notice Holds allowance to act on behalf of a user's Trove and deployed MUSD. The keeper
///         triggers `tick`, but all actions are bounded by the on-chain policy — a malicious
///         keeper has no power beyond paying gas.
contract HelmExecutor is ReentrancyGuard {
    using SafeERC20 for IERC20;
    using PolicyLib for RiskPolicy;

    enum State {
        HEALTHY,
        REBALANCE,
        DEFEND,
        CIRCUIT_BREAK
    }

    struct UserAccount {
        bool active;
        uint64 linkedAt;
        uint64 lastTickAt;
        uint256 idleMUSD;
    }

    struct TickReport {
        State state;
        uint256 icr;
        uint256 deployedMUSD;
        uint256 mintedMUSD;
        uint256 venueHealthMin;
        uint256 volatilityBps;
        bool breakerTripped;
    }

    HelmPolicyRegistry public immutable registry;
    HelmCircuitBreaker public immutable breaker;
    IBorrowerOperations public immutable borrowerOps;
    ITroveManager public immutable troveManager;
    IPriceFeed public immutable priceFeed;
    IERC20 public immutable musd;

    uint256 public constant MIN_TICK_INTERVAL = 20;
    uint256 public constant REBALANCE_TOLERANCE_BPS = 50;
    uint256 public constant MAX_FEE_PCT = 5e16;

    mapping(address => UserAccount) public accounts;
    mapping(address => mapping(address => uint256)) public userVenueShares;
    mapping(address => address[]) private _userVenueSet;
    mapping(address => mapping(address => uint256)) private _userVenueIndex; // 1-based

    function _addVenue(address user, address venue) internal {
        if (_userVenueIndex[user][venue] != 0) return;
        _userVenueSet[user].push(venue);
        _userVenueIndex[user][venue] = _userVenueSet[user].length;
    }

    function _removeVenue(address user, address venue) internal {
        uint256 idx = _userVenueIndex[user][venue];
        if (idx == 0) return;
        address[] storage arr = _userVenueSet[user];
        uint256 last = arr.length - 1;
        if (idx - 1 != last) {
            address moved = arr[last];
            arr[idx - 1] = moved;
            _userVenueIndex[user][moved] = idx;
        }
        arr.pop();
        delete _userVenueIndex[user][venue];
    }

    function userVenues(address user) external view returns (address[] memory) {
        return _userVenueSet[user];
    }

    event Initialized(address indexed owner, uint64 at);
    event IdleDeposited(address indexed owner, uint256 amount, uint256 newIdle);
    event IdleWithdrawn(address indexed owner, uint256 amount, uint256 newIdle);
    event Ticked(
        address indexed owner,
        State state,
        uint256 icr,
        uint256 deployedMUSD,
        uint256 mintedMUSD,
        uint256 venueHealthMin,
        uint256 volatilityBps,
        bool breakerTripped
    );
    event Rebalanced(address indexed owner, uint256 deployedBefore, uint256 deployedAfter, address venue);
    event Defended(address indexed owner, uint256 icrBefore, uint256 repaidMUSD, uint256 withdrawnMUSD);
    event CircuitUnwound(address indexed owner, uint256 totalWithdrawn);
    event EmergencyUnwound(address indexed owner, uint256 idleReturned);
    event HelmRevoked(address indexed owner);

    error NotActive();
    error AlreadyActive();
    error NoPolicy();
    error NotOwner();
    error TickTooSoon();
    error VenueNotAllowed();
    error NothingToRebalance();
    error ZeroAmount();

    constructor(
        HelmPolicyRegistry _registry,
        IBorrowerOperations _borrowerOps,
        ITroveManager _troveManager,
        IPriceFeed _priceFeed,
        IERC20 _musd
    ) {
        registry = _registry;
        borrowerOps = _borrowerOps;
        troveManager = _troveManager;
        priceFeed = _priceFeed;
        musd = _musd;
        breaker = new HelmCircuitBreaker(address(this));
    }

    // ─── user entry points ────────────────────────────────────────────────────────────────

    function initialize() external {
        if (accounts[msg.sender].active) revert AlreadyActive();
        if (!registry.hasPolicy(msg.sender)) revert NoPolicy();
        accounts[msg.sender] = UserAccount({active: true, linkedAt: uint64(block.timestamp), lastTickAt: 0, idleMUSD: 0});
        emit Initialized(msg.sender, uint64(block.timestamp));
    }

    function depositIdle(uint256 amount) external nonReentrant {
        if (amount == 0) revert ZeroAmount();
        UserAccount storage a = accounts[msg.sender];
        if (!a.active) revert NotActive();
        musd.safeTransferFrom(msg.sender, address(this), amount);
        a.idleMUSD += amount;
        emit IdleDeposited(msg.sender, amount, a.idleMUSD);
    }

    function withdrawIdle(uint256 amount) external nonReentrant {
        UserAccount storage a = accounts[msg.sender];
        if (!a.active) revert NotActive();
        if (amount == 0 || amount > a.idleMUSD) revert ZeroAmount();
        a.idleMUSD -= amount;
        musd.safeTransfer(msg.sender, amount);
        emit IdleWithdrawn(msg.sender, amount, a.idleMUSD);
    }

    function emergencyUnwind() external nonReentrant {
        UserAccount storage a = accounts[msg.sender];
        if (!a.active) revert NotActive();
        RiskPolicy memory p = registry.getPolicy(msg.sender);
        _unwindAll(msg.sender, p);
        uint256 idle = a.idleMUSD;
        a.idleMUSD = 0;
        if (idle > 0) musd.safeTransfer(msg.sender, idle);
        emit EmergencyUnwound(msg.sender, idle);
    }

    function revokeHelm() external nonReentrant {
        UserAccount storage a = accounts[msg.sender];
        if (!a.active) revert NotActive();
        RiskPolicy memory p = registry.getPolicy(msg.sender);
        _unwindAll(msg.sender, p);
        uint256 idle = a.idleMUSD;
        a.idleMUSD = 0;
        a.active = false;
        if (idle > 0) musd.safeTransfer(msg.sender, idle);
        emit HelmRevoked(msg.sender);
    }

    // ─── keeper entry point ───────────────────────────────────────────────────────────────

    struct TickCtx {
        address user;
        uint256 volatilityBps;
        uint256 icr;
        uint256 minted;
        uint256 deployed;
        uint256 healthMin;
        bool tripped;
    }

    /// @notice Permissionless keeper entry. `volatilityBps` is an off-chain-computed 1h
    ///         realized-volatility signal; the breaker's threshold lives in the policy.
    function tick(address user, uint256 volatilityBps) external nonReentrant returns (TickReport memory report) {
        UserAccount storage a = accounts[user];
        if (!a.active) revert NotActive();
        if (uint256(a.lastTickAt) + MIN_TICK_INTERVAL > block.timestamp) revert TickTooSoon();
        a.lastTickAt = uint64(block.timestamp);

        RiskPolicy memory p = registry.getPolicy(user);
        if (p.owner != user) revert NoPolicy();

        TickCtx memory ctx;
        ctx.user = user;
        ctx.volatilityBps = volatilityBps;
        _readSnapshot(ctx, p);
        ctx.tripped = _runBreaker(ctx, p);

        State s = _actOnState(ctx, p);

        report = TickReport({
            state: s,
            icr: ctx.icr,
            deployedMUSD: ctx.deployed,
            mintedMUSD: ctx.minted,
            venueHealthMin: ctx.healthMin,
            volatilityBps: volatilityBps,
            breakerTripped: ctx.tripped
        });
        emit Ticked(user, s, ctx.icr, ctx.deployed, ctx.minted, ctx.healthMin, volatilityBps, ctx.tripped);
    }

    function _readSnapshot(TickCtx memory ctx, RiskPolicy memory p) internal {
        uint256 price = priceFeed.fetchPrice();
        ctx.icr = troveManager.getCurrentICR(ctx.user, price);
        ctx.minted = troveManager.getTroveDebt(ctx.user);
        (ctx.deployed, ctx.healthMin) = _readVenueState(ctx.user, p);
    }

    function _runBreaker(TickCtx memory ctx, RiskPolicy memory p) internal returns (bool) {
        HelmCircuitBreaker.Signals memory signals = HelmCircuitBreaker.Signals({
            volatilityBps: ctx.volatilityBps,
            volatilityThresholdBps: p.volatilityCircuitBps,
            venueHealth: ctx.healthMin,
            venueHealthFloor: p.venueHealthFloor,
            icr: ctx.icr,
            minICR: p.minICR
        });
        return breaker.checkAndUpdate(ctx.user, signals);
    }

    function _actOnState(TickCtx memory ctx, RiskPolicy memory p) internal returns (State s) {
        if (ctx.tripped) {
            _unwindAll(ctx.user, p);
            return State.CIRCUIT_BREAK;
        }
        if (ctx.icr < _defendBand(p)) {
            _defend(ctx.user, p, ctx.icr, ctx.deployed);
            return State.DEFEND;
        }
        if (_needsRebalance(p, ctx.minted, ctx.deployed, ctx.user)) {
            _rebalance(ctx.user, p, ctx.minted, ctx.deployed);
            return State.REBALANCE;
        }
        return State.HEALTHY;
    }

    // ─── views ────────────────────────────────────────────────────────────────────────────

    function deployedMUSDOf(address user) external view returns (uint256 total) {
        address[] storage mine = _userVenueSet[user];
        for (uint256 i = 0; i < mine.length; i++) {
            uint256 shares = userVenueShares[user][mine[i]];
            if (shares > 0) total += IHelmVenueAdapter(mine[i]).sharesToMUSD(shares);
        }
    }

    function venueBalanceOf(address user, address venue) external view returns (uint256) {
        uint256 shares = userVenueShares[user][venue];
        if (shares == 0) return 0;
        return IHelmVenueAdapter(venue).sharesToMUSD(shares);
    }

    // ─── internal: state read ─────────────────────────────────────────────────────────────

    function _readVenueState(address user, RiskPolicy memory p)
        internal
        view
        returns (uint256 totalDeployed, uint256 healthMin)
    {
        healthMin = type(uint256).max;
        address[] storage mine = _userVenueSet[user];
        for (uint256 i = 0; i < mine.length; i++) {
            address v = mine[i];
            uint256 shares = userVenueShares[user][v];
            if (shares > 0) totalDeployed += IHelmVenueAdapter(v).sharesToMUSD(shares);
            uint256 h = _safeHealth(v);
            if (h < healthMin) healthMin = h;
        }
        uint256 len = p.allowedVenues.length;
        for (uint256 i = 0; i < len; i++) {
            uint256 h = _safeHealth(p.allowedVenues[i]);
            if (h < healthMin) healthMin = h;
        }
        if (healthMin == type(uint256).max) healthMin = PolicyLib.WAD;
    }

    function _safeHealth(address venue) internal view returns (uint256) {
        (bool ok, bytes memory data) = venue.staticcall(abi.encodeWithSelector(IHelmVenueAdapter.healthScore.selector));
        if (!ok || data.length < 32) return 0;
        return abi.decode(data, (uint256));
    }

    function _defendBand(RiskPolicy memory p) internal pure returns (uint256) {
        return p.minICR + (p.targetICR - p.minICR) / 2;
    }

    function _needsRebalance(RiskPolicy memory p, uint256 minted, uint256 deployed, address user)
        internal
        view
        returns (bool)
    {
        if (minted == 0) return false;
        uint256 deployedBps = (deployed * PolicyLib.BPS_DENOMINATOR) / minted;

        uint256 targetBps = p.maxDeployedBps > 500 ? p.maxDeployedBps - 500 : p.maxDeployedBps;
        if (deployedBps + REBALANCE_TOLERANCE_BPS < targetBps) return true;
        if (deployedBps > p.maxDeployedBps) return true;

        uint256 len = p.allowedVenues.length;
        for (uint256 i = 0; i < len; i++) {
            address v = p.allowedVenues[i];
            uint256 shares = userVenueShares[user][v];
            if (shares == 0) continue;
            uint256 bal = IHelmVenueAdapter(v).sharesToMUSD(shares);
            if (minted > 0 && (bal * PolicyLib.BPS_DENOMINATOR) / minted > p.maxPerVenueBps) return true;
        }
        return false;
    }

    // ─── internal: actions ────────────────────────────────────────────────────────────────

    function _rebalance(address user, RiskPolicy memory p, uint256 minted, uint256 deployed) internal {
        uint256 targetBps = p.maxDeployedBps > 500 ? p.maxDeployedBps - 500 : p.maxDeployedBps;
        uint256 targetDeployed = (minted * targetBps) / PolicyLib.BPS_DENOMINATOR;
        uint256 maxPerVenue = (minted * p.maxPerVenueBps) / PolicyLib.BPS_DENOMINATOR;

        // First pass: trim any venue above the per-venue cap back to the cap.
        uint256 len = p.allowedVenues.length;
        for (uint256 i = 0; i < len; i++) {
            address v = p.allowedVenues[i];
            uint256 shares = userVenueShares[user][v];
            if (shares == 0) continue;
            uint256 bal = IHelmVenueAdapter(v).sharesToMUSD(shares);
            if (bal > maxPerVenue) {
                uint256 excess = bal - maxPerVenue;
                uint256 sharesToBurn = (shares * excess) / bal;
                _withdrawShares(user, v, sharesToBurn);
            }
        }

        // Re-read after trimming.
        (uint256 deployedAfterTrim, ) = _readVenueState(user, p);

        if (deployedAfterTrim > targetDeployed) {
            uint256 excess = deployedAfterTrim - targetDeployed;
            _trimProportional(user, p, excess);
            emit Rebalanced(user, deployed, deployedAfterTrim - excess, address(0));
            return;
        }
        if (deployedAfterTrim + REBALANCE_TOLERANCE_BPS * minted / PolicyLib.BPS_DENOMINATOR < targetDeployed) {
            uint256 gap = targetDeployed - deployedAfterTrim;
            UserAccount storage a = accounts[user];
            if (gap > a.idleMUSD) gap = a.idleMUSD;
            if (gap == 0) return;
            address venue = _pickDepositVenue(user, p, minted);
            if (venue == address(0)) return;
            _depositToVenue(user, venue, gap);
            emit Rebalanced(user, deployed, deployedAfterTrim + gap, venue);
        }
    }

    function _defend(address user, RiskPolicy memory p, uint256 icrBefore, uint256 deployed) internal {
        uint256 minted = troveManager.getTroveDebt(user);
        if (minted == 0) return;

        uint256 targetDebt = _targetDebtForICR(user, p.targetICR);
        uint256 repayNeeded = minted > targetDebt ? minted - targetDebt : 0;
        if (repayNeeded == 0) return;

        uint256 withdrawn = _withdrawToCover(user, p, repayNeeded, deployed);
        UserAccount storage a = accounts[user];

        uint256 available = a.idleMUSD;
        uint256 toRepay = available < repayNeeded ? available : repayNeeded;
        if (toRepay == 0) return;

        a.idleMUSD -= toRepay;
        musd.forceApprove(address(borrowerOps), toRepay);
        borrowerOps.repayMUSDFor(user, toRepay, address(0), address(0));

        emit Defended(user, icrBefore, toRepay, withdrawn);
    }

    function _unwindAll(address user, RiskPolicy memory) internal {
        uint256 totalOut;
        address[] storage mine = _userVenueSet[user];
        while (mine.length > 0) {
            address v = mine[mine.length - 1];
            uint256 shares = userVenueShares[user][v];
            if (shares == 0) {
                _removeVenue(user, v);
                continue;
            }
            totalOut += _withdrawShares(user, v, shares);
        }
        if (totalOut > 0) emit CircuitUnwound(user, totalOut);
    }

    // ─── internal: helpers ────────────────────────────────────────────────────────────────

    function _withdrawShares(address user, address venue, uint256 shares) internal returns (uint256 out) {
        if (shares == 0) return 0;
        userVenueShares[user][venue] -= shares;
        out = IHelmVenueAdapter(venue).withdraw(shares);
        accounts[user].idleMUSD += out;
        if (userVenueShares[user][venue] == 0) _removeVenue(user, venue);
    }

    function _depositToVenue(address user, address venue, uint256 amount) internal returns (uint256 shares) {
        if (amount == 0) return 0;
        UserAccount storage a = accounts[user];
        a.idleMUSD -= amount;
        musd.forceApprove(venue, amount);
        shares = IHelmVenueAdapter(venue).deposit(amount);
        userVenueShares[user][venue] += shares;
        _addVenue(user, venue);
    }

    function _trimProportional(address user, RiskPolicy memory, uint256 amountToFree) internal {
        uint256 remaining = amountToFree;
        address[] storage mine = _userVenueSet[user];
        // Iterate backwards because _withdrawShares may pop entries when shares go to zero.
        for (uint256 i = mine.length; i > 0 && remaining > 0;) {
            i--;
            address v = mine[i];
            uint256 shares = userVenueShares[user][v];
            if (shares == 0) continue;
            uint256 bal = IHelmVenueAdapter(v).sharesToMUSD(shares);
            if (bal == 0) continue;
            uint256 take = remaining > bal ? bal : remaining;
            uint256 sharesToBurn = (shares * take) / bal;
            if (sharesToBurn == 0) sharesToBurn = 1;
            if (sharesToBurn > shares) sharesToBurn = shares;
            uint256 out = _withdrawShares(user, v, sharesToBurn);
            remaining = out >= remaining ? 0 : remaining - out;
        }
    }

    function _withdrawToCover(address user, RiskPolicy memory p, uint256 need, uint256 deployed)
        internal
        returns (uint256 withdrawn)
    {
        if (need == 0 || deployed == 0) return 0;
        uint256 take = need > deployed ? deployed : need;
        _trimProportional(user, p, take);
        return take;
    }

    function _pickDepositVenue(address user, RiskPolicy memory p, uint256 minted) internal view returns (address) {
        uint256 cap = (minted * p.maxPerVenueBps) / PolicyLib.BPS_DENOMINATOR;
        uint256 bestRoom;
        address bestVenue;
        uint256 len = p.allowedVenues.length;
        for (uint256 i = 0; i < len; i++) {
            address v = p.allowedVenues[i];
            uint256 shares = userVenueShares[user][v];
            uint256 bal = shares == 0 ? 0 : IHelmVenueAdapter(v).sharesToMUSD(shares);
            if (bal >= cap) continue;
            uint256 room = cap - bal;
            if (room > bestRoom && IHelmVenueAdapter(v).healthScore() >= p.venueHealthFloor) {
                bestRoom = room;
                bestVenue = v;
            }
        }
        return bestVenue;
    }

    function _targetDebtForICR(address user, uint256 targetICR) internal view returns (uint256) {
        uint256 price = priceFeed.lastGoodPrice();
        uint256 coll = troveManager.getTroveColl(user);
        if (coll == 0 || price == 0 || targetICR == 0) return 0;
        return (coll * price) / targetICR;
    }
}
