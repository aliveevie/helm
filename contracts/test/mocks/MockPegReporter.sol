// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

contract MockPegReporter {
    uint256 public pegPrice = 1e18;

    function setPeg(uint256 _price) external {
        pegPrice = _price;
    }
}
