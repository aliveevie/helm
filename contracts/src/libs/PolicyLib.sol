// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

struct RiskPolicy {
    address owner;
    uint256 targetICR;
    uint256 minICR;
    uint256 maxDeployedBps;
    address[] allowedVenues;
    uint256 maxPerVenueBps;
    uint256 volatilityCircuitBps;
    uint256 venueHealthFloor;
    uint256 nonce;
    uint256 deadline;
}

library PolicyLib {
    bytes32 internal constant RISK_POLICY_TYPEHASH = keccak256(
        "RiskPolicy(address owner,uint256 targetICR,uint256 minICR,uint256 maxDeployedBps,address[] allowedVenues,uint256 maxPerVenueBps,uint256 volatilityCircuitBps,uint256 venueHealthFloor,uint256 nonce,uint256 deadline)"
    );

    uint256 internal constant BPS_DENOMINATOR = 10_000;
    uint256 internal constant WAD = 1e18;
    uint256 internal constant MCR_WAD = 1.1e18;

    function hash(RiskPolicy memory p) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                RISK_POLICY_TYPEHASH,
                p.owner,
                p.targetICR,
                p.minICR,
                p.maxDeployedBps,
                keccak256(abi.encodePacked(p.allowedVenues)),
                p.maxPerVenueBps,
                p.volatilityCircuitBps,
                p.venueHealthFloor,
                p.nonce,
                p.deadline
            )
        );
    }

    function validate(RiskPolicy memory p) internal pure {
        require(p.owner != address(0), "PolicyLib: zero owner");
        require(p.minICR >= MCR_WAD, "PolicyLib: minICR < MCR");
        require(p.targetICR > p.minICR, "PolicyLib: targetICR <= minICR");
        require(p.maxDeployedBps <= BPS_DENOMINATOR, "PolicyLib: maxDeployedBps > 100%");
        require(p.maxPerVenueBps <= BPS_DENOMINATOR, "PolicyLib: maxPerVenueBps > 100%");
        require(p.maxPerVenueBps > 0, "PolicyLib: maxPerVenueBps == 0");
        require(p.allowedVenues.length > 0, "PolicyLib: no venues");
        require(p.venueHealthFloor <= WAD, "PolicyLib: health > 1e18");
    }

    function isVenueAllowed(RiskPolicy memory p, address venue) internal pure returns (bool) {
        uint256 len = p.allowedVenues.length;
        for (uint256 i = 0; i < len; i++) {
            if (p.allowedVenues[i] == venue) return true;
        }
        return false;
    }
}
