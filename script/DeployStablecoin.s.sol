// SPDX-License-Identifier: MIT

pragma solidity 0.8.19;

import {Script} from "forge-std/Script.sol";
import {DecentralizedStableCoin} from "../src/DecentralizedStableCoin.sol";
import {DSCEngine} from "../src/DSCEngine.sol";

contract DeployStablecoin is Script {
    address constant WETH = 0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14;

    address constant WBTC = 0xAAF48BD21155Efeff9CA3699659c96BC86539B49;

    address private constant ETH_USD_PRICE_FEED =
        0x694AA1769357215DE4FAC081bf1f309aDC325306;

    address private constant BTC_USD_PRICE_FEED =
        0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43;

    function run() external returns (DecentralizedStableCoin, DSCEngine) {
        require(block.chainid == 11155111, "Only Sepolia network");

        require(
            WETH.code.length > 0 && WBTC.code.length > 0,
            "Collateral token not deployed"
        );

        require(
            ETH_USD_PRICE_FEED.code.length > 0 &&
                BTC_USD_PRICE_FEED.code.length > 0,
            "Price feed not deployed"
        );
        vm.startBroadcast();

        DecentralizedStableCoin dsc = new DecentralizedStableCoin();

        address[] memory tokenAddresses = new address[](2);

        tokenAddresses[0] = WETH;
        tokenAddresses[1] = WBTC;

        address[] memory priceFeedAddresses = new address[](2);

        priceFeedAddresses[0] = ETH_USD_PRICE_FEED;
        priceFeedAddresses[1] = BTC_USD_PRICE_FEED;

        DSCEngine engine = new DSCEngine(
            tokenAddresses,
            priceFeedAddresses,
            address(dsc)
        );

        dsc.transferOwnership(address(engine));

        vm.stopBroadcast();

        return (dsc, engine);
    }
}
