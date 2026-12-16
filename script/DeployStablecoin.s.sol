
// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {Script, console2} from "forge-std/Script.sol";
import {DecentralizedStableCoin} from "../src/DecentralizedStableCoin.sol";
import {DSCEngine} from "../src/DSCEngine.sol";
import {MockV3Aggregator} from "../src/mocks/MockV3Aggregator.sol";

contract DeployStablecoin is Script {
    address constant WETH = 0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14;

    address constant WBTC = 0xAAF48BD21155Efeff9CA3699659c96BC86539B49;

    address constant BTC_USD_PRICE_FEED =
        0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43;

    function run()
        external
        returns (DecentralizedStableCoin, DSCEngine)
    {
        require(block.chainid == 11155111, "Only Sepolia");

        require(
            WETH.code.length > 0 && WBTC.code.length > 0,
            "Collateral token not deployed"
        );

        vm.startBroadcast();

        // Deploy controllable ETH price feed
        MockV3Aggregator ethUsdMock =
            new MockV3Aggregator(8, 2000e8);

        // Deploy DSC
        DecentralizedStableCoin dsc =
            new DecentralizedStableCoin();

        address[] memory tokenAddresses = new address[](2);
        tokenAddresses[0] = WETH;
        tokenAddresses[1] = WBTC;

        address[] memory priceFeedAddresses = new address[](2);
        priceFeedAddresses[0] = address(ethUsdMock);
        priceFeedAddresses[1] = BTC_USD_PRICE_FEED;

        // Deploy engine
        DSCEngine engine = new DSCEngine(
            tokenAddresses,
            priceFeedAddresses,
            address(dsc)
        );

        dsc.transferOwnership(address(engine));

        console2.log("Mock ETH/USD:", address(ethUsdMock));
        console2.log("DSC:", address(dsc));
        console2.log("DSCEngine:", address(engine));

        vm.stopBroadcast();

        return (dsc, engine);
    }
}
