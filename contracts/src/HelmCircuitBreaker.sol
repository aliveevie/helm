// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title HelmCircuitBreaker
/// @notice Per-user hysteresis state machine with three inputs: BTC volatility,
///         aggregate venue health, and trove ICR. Any tripped input moves state to
///         CIRCUIT_BREAK. Does NOT auto-reset — only the policy owner can clear it.
contract HelmCircuitBreaker {
    enum Reason {
        NONE,
        VOLATILITY,
        VENUE_HEALTH,
        ICR
    }

    struct BreakerState {
        bool tripped;
        uint64 trippedAt;
        Reason reason;
        uint256 signal;
        uint64 lastVolTs;
        uint64 lastHealthTs;
        uint64 lastIcrTs;
    }

    struct Signals {
        uint256 volatilityBps;
        uint256 volatilityThresholdBps;
        uint256 venueHealth;
        uint256 venueHealthFloor;
        uint256 icr;
        uint256 minICR;
    }

    address public immutable executor;

    mapping(address => BreakerState) private _state;

    event Tripped(address indexed user, Reason reason, uint256 signal, uint64 at);
    event Reset(address indexed user);

    error NotExecutor();
    error NotTripped();
    error AlreadyTripped();

    modifier onlyExecutor() {
        if (msg.sender != executor) revert NotExecutor();
        _;
    }

    constructor(address _executor) {
        executor = _executor;
    }

    /// @notice Executor pushes the latest signals. If any threshold is breached and the
    ///         user is not already tripped, the breaker trips. Returns the current tripped flag.
    function checkAndUpdate(address user, Signals calldata s) external onlyExecutor returns (bool tripped) {
        BreakerState storage st = _state[user];
        uint64 nowTs = uint64(block.timestamp);
        st.lastVolTs = nowTs;
        st.lastHealthTs = nowTs;
        st.lastIcrTs = nowTs;

        if (st.tripped) return true;

        if (s.icr < s.minICR) {
            _trip(st, user, Reason.ICR, s.icr, nowTs);
            return true;
        }
        if (s.volatilityBps >= s.volatilityThresholdBps && s.volatilityThresholdBps > 0) {
            _trip(st, user, Reason.VOLATILITY, s.volatilityBps, nowTs);
            return true;
        }
        if (s.venueHealth < s.venueHealthFloor) {
            _trip(st, user, Reason.VENUE_HEALTH, s.venueHealth, nowTs);
            return true;
        }
        return false;
    }

    function _trip(BreakerState storage st, address user, Reason r, uint256 signal, uint64 at) private {
        st.tripped = true;
        st.reason = r;
        st.signal = signal;
        st.trippedAt = at;
        emit Tripped(user, r, signal, at);
    }

    /// @notice Reset by the policy owner. Executor may not reset.
    function reset() external {
        BreakerState storage st = _state[msg.sender];
        if (!st.tripped) revert NotTripped();
        st.tripped = false;
        st.reason = Reason.NONE;
        st.signal = 0;
        st.trippedAt = 0;
        emit Reset(msg.sender);
    }

    function isTripped(address user) external view returns (bool) {
        return _state[user].tripped;
    }

    function stateOf(address user) external view returns (BreakerState memory) {
        return _state[user];
    }
}
