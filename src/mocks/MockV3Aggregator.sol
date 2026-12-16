
// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {AggregatorV3Interface} from
    "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

contract MockV3Aggregator is AggregatorV3Interface {
    uint8 private immutable i_decimals;
    int256 private s_answer;
    uint80 private s_roundId;
    uint256 private s_updatedAt;

    constructor(uint8 decimals_, int256 initialPrice) {
        i_decimals = decimals_;
        s_roundId = 1;
        s_answer = initialPrice;
        s_updatedAt = block.timestamp;
    }

    function setPrice(int256 newPrice) external {
        require(newPrice > 0, "Invalid price");

        s_roundId++;
        s_answer = newPrice;
        s_updatedAt = block.timestamp;
    }

    function decimals() external view override returns (uint8) {
        return i_decimals;
    }

    function description() external pure override returns (string memory) {
        return "Mock ETH / USD";
    }

    function version() external pure override returns (uint256) {
        return 1;
    }

    function latestRoundData()
        external
        view
        override
        returns (
            uint80,
            int256,
            uint256,
            uint256,
            uint80
        )
    {
        return (
            s_roundId,
            s_answer,
            s_updatedAt,
            s_updatedAt,
            s_roundId
        );
    }

    function getRoundData(uint80 requestedRoundId)
        external
        view
        override
        returns (
            uint80,
            int256,
            uint256,
            uint256,
            uint80
        )
    {
        require(requestedRoundId == s_roundId, "Round not found");

        return (
            s_roundId,
            s_answer,
            s_updatedAt,
            s_updatedAt,
            s_roundId
        );
    }
}
