// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ITroveManager} from "../../src/interfaces/ITroveManager.sol";

/// @notice Minimal Liquity-style trove bookkeeping sufficient for Helm tests.
///         ICR = coll * price / debt, all in WAD.
contract MockTroveManager is ITroveManager {
    struct Trove {
        uint256 coll;
        uint256 debt;
        uint256 status;
    }

    uint256 public constant WAD = 1e18;

    mapping(address => Trove) private _troves;

    function setTrove(address borrower, uint256 coll, uint256 debt) external {
        _troves[borrower] = Trove({coll: coll, debt: debt, status: 1});
    }

    function increaseColl(address borrower, uint256 amount) external {
        _troves[borrower].coll += amount;
    }

    function decreaseColl(address borrower, uint256 amount) external {
        _troves[borrower].coll -= amount;
    }

    function increaseDebt(address borrower, uint256 amount) external {
        _troves[borrower].debt += amount;
    }

    function decreaseDebt(address borrower, uint256 amount) external {
        Trove storage t = _troves[borrower];
        if (amount >= t.debt) {
            t.debt = 0;
        } else {
            t.debt -= amount;
        }
    }

    function getCurrentICR(address borrower, uint256 price) external view override returns (uint256) {
        Trove memory t = _troves[borrower];
        if (t.debt == 0) return type(uint256).max;
        return (t.coll * price) / t.debt;
    }

    function getTroveColl(address borrower) external view override returns (uint256) {
        return _troves[borrower].coll;
    }

    function getTroveDebt(address borrower) external view override returns (uint256) {
        return _troves[borrower].debt;
    }

    function getTroveStatus(address borrower) external view override returns (uint256) {
        return _troves[borrower].status;
    }
}
