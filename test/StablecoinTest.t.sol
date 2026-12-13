// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {Test} from "forge-std/Test.sol";
import {DecentralizedStableCoin} from "../src/DecentralizedStableCoin.sol";
import {DSCEngine} from "../src/DSCEngine.sol";
import {AggregatorV3Interface} from "../src/libraries/OracleLib.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

// ==========================================
// MOCK COLLATERAL TOKEN
// ==========================================

contract MockERC20 is ERC20 {
    uint8 private immutable i_decimals;

    constructor(
        string memory name,
        string memory symbol,
        uint8 decimals_
    ) ERC20(name, symbol) {
        i_decimals = decimals_;
    }

    function decimals() public view override returns (uint8) {
        return i_decimals;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

// ==========================================
// MOCK CHAINLINK PRICE FEED
// ==========================================

contract MockV3Aggregator is AggregatorV3Interface {
    uint8 private immutable i_decimals;
    int256 private s_answer;
    uint80 private s_roundId;
    uint256 private s_updatedAt;

    constructor(uint8 decimals_, int256 initialAnswer) {
        i_decimals = decimals_;
        s_answer = initialAnswer;
        s_roundId = 1;
        s_updatedAt = block.timestamp;
    }

    function decimals() external view override returns (uint8) {
        return i_decimals;
    }

    function description() external pure override returns (string memory) {
        return "Mock USD Price Feed";
    }

    function version() external pure override returns (uint256) {
        return 1;
    }

    function getRoundData(
        uint80 roundId
    )
        external
        view
        override
        returns (uint80, int256, uint256, uint256, uint80)
    {
        return (roundId, s_answer, s_updatedAt, s_updatedAt, roundId);
    }

    function latestRoundData()
        external
        view
        override
        returns (uint80, int256, uint256, uint256, uint80)
    {
        return (s_roundId, s_answer, s_updatedAt, s_updatedAt, s_roundId);
    }

    function updateAnswer(int256 newAnswer) external {
        s_answer = newAnswer;
        s_roundId++;
        s_updatedAt = block.timestamp;
    }

    function setUpdatedAt(uint256 timestamp) external {
        s_updatedAt = timestamp;
    }
}

// ==========================================
// INVARIANT HANDLER
// ==========================================

contract DepositHandler {
    DSCEngine private immutable i_engine;
    MockERC20 private immutable i_token;

    constructor(DSCEngine engine, MockERC20 token) {
        i_engine = engine;
        i_token = token;
    }

    function deposit(uint256 rawAmount) external {
        uint256 amount = boundAmount(rawAmount);

        i_token.mint(address(this), amount);

        i_token.approve(address(i_engine), amount);

        i_engine.depositCollateral(address(i_token), amount);
    }

    function boundAmount(uint256 amount) internal pure returns (uint256) {
        return (amount % 1e18) + 1;
    }
}

// ==========================================
// MAIN TEST CONTRACT
// ==========================================

contract StablecoinTest is Test {
    uint256 private constant STARTING_BALANCE = 100 ether;

    uint256 private constant ETH_PRICE = 2000e8;
    uint256 private constant BTC_PRICE = 30000e8;

    address private constant USER = address(1);
    address private constant LIQUIDATOR = address(2);

    DecentralizedStableCoin private dsc;
    DSCEngine private engine;

    MockERC20 private weth;
    MockERC20 private wbtc;

    MockV3Aggregator private ethUsdPriceFeed;
    MockV3Aggregator private btcUsdPriceFeed;

    function setUp() public {
        weth = new MockERC20("Wrapped Ether", "WETH", 18);
        wbtc = new MockERC20("Wrapped Bitcoin", "WBTC", 8);

        ethUsdPriceFeed = new MockV3Aggregator(8, int256(ETH_PRICE));
        btcUsdPriceFeed = new MockV3Aggregator(8, int256(BTC_PRICE));

        dsc = new DecentralizedStableCoin();

        address[] memory tokens = new address[](2);
        tokens[0] = address(weth);
        tokens[1] = address(wbtc);

        address[] memory feeds = new address[](2);
        feeds[0] = address(ethUsdPriceFeed);
        feeds[1] = address(btcUsdPriceFeed);

        engine = new DSCEngine(tokens, feeds, address(dsc));

        dsc.transferOwnership(address(engine));

        weth.mint(USER, STARTING_BALANCE);
        wbtc.mint(USER, 10 * 1e8);

        weth.mint(LIQUIDATOR, STARTING_BALANCE);

        vm.prank(USER);
        weth.approve(address(engine), type(uint256).max);

        vm.prank(USER);
        wbtc.approve(address(engine), type(uint256).max);

        vm.prank(LIQUIDATOR);
        weth.approve(address(engine), type(uint256).max);
    }

    // ======================================
    // DSC TESTS
    // ======================================

    function testDSCInitialSupplyIsZero() public view {
        assertEq(dsc.totalSupply(), 0);
    }

    function testEngineIsDSCOwner() public view {
        assertEq(dsc.owner(), address(engine));
    }

    function testOnlyOwnerCanMintDSC() public {
        vm.expectRevert();
        vm.prank(USER);
        dsc.mint(USER, 100 ether);
    }

    function testOnlyOwnerCanBurnDSC() public {
        vm.prank(address(engine));
        dsc.mint(USER, 100 ether);

        vm.expectRevert();
        vm.prank(USER);
        dsc.burn(10 ether);
    }

    // ======================================
    // CONSTRUCTOR TESTS
    // ======================================

    function testConstructorRejectsMismatchedArrays() public {
        address[] memory tokens = new address[](1);
        address[] memory feeds = new address[](2);

        tokens[0] = address(weth);
        feeds[0] = address(ethUsdPriceFeed);
        feeds[1] = address(btcUsdPriceFeed);

        vm.expectRevert(
            DSCEngine
                .DSCEngine__TokenAddressesAndPriceFeedAddressesAmountsDontMatch
                .selector
        );

        new DSCEngine(tokens, feeds, address(dsc));
    }

    function testCollateralTokensAreRegistered() public view {
        address[] memory tokens = engine.getCollateralTokens();

        assertEq(tokens.length, 2);
        assertEq(tokens[0], address(weth));
        assertEq(tokens[1], address(wbtc));
    }

    // ======================================
    // PRICE CONVERSION TESTS
    // ======================================

    function testGetUsdValueForOneETH() public view {
        uint256 value = engine.getUsdValue(address(weth), 1 ether);

        assertEq(value, 2000 ether);
    }

    function testGetTokenAmountFromUsd() public view {
        uint256 amount = engine.getTokenAmountFromUsd(address(weth), 100 ether);

        assertEq(amount, 0.05 ether);
    }

    function testGetUsdValueForZeroCollateral() public view {
        assertEq(engine.getUsdValue(address(weth), 0), 0);
    }

    // ======================================
    // COLLATERAL DEPOSIT TESTS
    // ======================================

    function testDepositCollateral() public {
        uint256 amount = 1 ether;

        vm.prank(USER);
        engine.depositCollateral(address(weth), amount);

        assertEq(
            engine.getCollateralBalanceOfUser(USER, address(weth)),
            amount
        );

        assertEq(weth.balanceOf(address(engine)), amount);
    }

    function testDepositCollateralAndMintDSC() public {
        vm.prank(USER);
        engine.depositCollateralAndMintDsc(address(weth), 1 ether, 1000 ether);

        assertEq(dsc.balanceOf(USER), 1000 ether);

        (uint256 debt, ) = engine.getAccountInformation(USER);

        assertEq(debt, 1000 ether);
    }

    function testCannotDepositZeroCollateral() public {
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);

        vm.prank(USER);
        engine.depositCollateral(address(weth), 0);
    }

    function testCannotDepositUnapprovedToken() public {
        MockERC20 randomToken = new MockERC20("Random", "RND", 18);

        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__TokenNotAllowed.selector,
                address(randomToken)
            )
        );

        vm.prank(USER);
        engine.depositCollateral(address(randomToken), 1 ether);
    }

    // ======================================
    // MINT TESTS
    // ======================================

    function testMintDSC() public {
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.mintDsc(500 ether);

        vm.stopPrank();

        assertEq(dsc.balanceOf(USER), 500 ether);
    }

    function testCannotMintWithoutCollateral() public {
        vm.expectPartialRevert(
            DSCEngine.DSCEngine__BreaksHealthFactor.selector
        );

        vm.prank(USER);
        engine.mintDsc(100 ether);
    }

    function testCannotMintZeroDSC() public {
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);

        vm.prank(USER);
        engine.mintDsc(0);
    }

    function testCannotMintMoreThanHealthFactorAllows() public {
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);

        vm.expectPartialRevert(
            DSCEngine.DSCEngine__BreaksHealthFactor.selector
        );

        engine.mintDsc(2000 ether);

        vm.stopPrank();
    }

    // ======================================
    // HEALTH FACTOR TESTS
    // ======================================

    function testHealthFactorWithNoDebtIsMax() public view {
        assertEq(engine.getHealthFactor(USER), type(uint256).max);
    }

    function testHealthFactorCalculation() public view {
        uint256 healthFactor = engine.calculateHealthFactor(
            100 ether,
            200 ether
        );

        assertEq(healthFactor, 1 ether);
    }

    function testHealthFactorAfterMinting() public {
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.mintDsc(500 ether);

        vm.stopPrank();

        assertGt(engine.getHealthFactor(USER), 1 ether);
    }

    // ======================================
    // REDEEM TESTS
    // ======================================

    function testRedeemCollateral() public {
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.redeemCollateral(address(weth), 0.5 ether);

        vm.stopPrank();

        assertEq(
            engine.getCollateralBalanceOfUser(USER, address(weth)),
            0.5 ether
        );

        assertEq(weth.balanceOf(USER), 99.5 ether);
    }

    function testCannotRedeemCollateralIfHealthFactorBreaks() public {
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.mintDsc(900 ether);

        vm.expectPartialRevert(
            DSCEngine.DSCEngine__BreaksHealthFactor.selector
        );

        engine.redeemCollateral(address(weth), 0.5 ether);

        vm.stopPrank();
    }

    // ======================================
    // BURN TESTS
    // ======================================

    function testBurnDSC() public {
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.mintDsc(500 ether);

        dsc.approve(address(engine), 200 ether);
        engine.burnDsc(200 ether);

        vm.stopPrank();

        (uint256 debt, ) = engine.getAccountInformation(USER);

        assertEq(debt, 300 ether);
        assertEq(dsc.balanceOf(USER), 300 ether);
    }

    function testCannotBurnZeroDSC() public {
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);

        vm.prank(USER);
        engine.burnDsc(0);
    }

    // ======================================
    // PRICE CHANGE TESTS
    // ======================================

    function testPriceDropCanBreakHealthFactor() public {
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.mintDsc(900 ether);

        vm.stopPrank();

        ethUsdPriceFeed.updateAnswer(1000e8);

        assertLt(engine.getHealthFactor(USER), 1 ether);
    }
    function testRevertsWhenPriceFeedIsStale() public {
        // Move blockchain time forward
        vm.warp(10 hours);

        // Set oracle timestamp 4 hours in the past
        ethUsdPriceFeed.setUpdatedAt(block.timestamp - 4 hours);

        // Expect stale price error
        vm.expectRevert(abi.encodeWithSignature("OracleLib__StalePrice()"));

        engine.getUsdValue(address(weth), 1 ether);
    }

    function testRevertsWhenPriceFeedTimestampIsInFuture() public {
        vm.warp(10 hours);

        ethUsdPriceFeed.setUpdatedAt(block.timestamp + 1 hours);

        vm.expectRevert(abi.encodeWithSignature("OracleLib__StalePrice()"));

        engine.getUsdValue(address(weth), 1 ether);
    }

    // ======================================
    // FUZZ TESTS
    // ======================================

    function testFuzzGetUsdValue(uint96 rawAmount) public view {
        uint256 amount = bound(rawAmount, 1, 100 ether);

        uint256 value = engine.getUsdValue(address(weth), amount);

        assertEq(value, (amount * 2000));
    }

    function testFuzzCalculateHealthFactor(
        uint96 rawDebt,
        uint96 rawCollateral
    ) public view {
        uint256 debt = bound(rawDebt, 1, 1_000_000 ether);
        uint256 collateral = bound(rawCollateral, 1, 1_000_000 ether);

        uint256 healthFactor = engine.calculateHealthFactor(debt, collateral);

        uint256 expected = (collateral * 50) / 100;
        expected = (expected * 1e18) / debt;

        assertEq(healthFactor, expected);
    }

    // ======================================
    // LIQUIDATION TEST
    // ======================================

    function testLiquidationImprovesUserHealthFactor() public {
        // Ali deposits collateral and mints DSC
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.mintDsc(900 ether);

        vm.stopPrank();

        // ETH price drops from $2000 to $1000
        ethUsdPriceFeed.updateAnswer(1000e8);

        // Ahmed deposits collateral and mints his own DSC
        vm.startPrank(LIQUIDATOR);

        engine.depositCollateral(address(weth), 2 ether);
        engine.mintDsc(500 ether);

        dsc.approve(address(engine), 500 ether);

        uint256 startingHealthFactor = engine.getHealthFactor(USER);

        // Ahmed liquidates 400 DSC of Ali's debt
        engine.liquidate(address(weth), USER, 400 ether);

        uint256 endingHealthFactor = engine.getHealthFactor(USER);

        vm.stopPrank();

        // Health factor must improve
        assertGt(endingHealthFactor, startingHealthFactor);

        // Ali's remaining debt must be 500 DSC
        (uint256 aliDebt, ) = engine.getAccountInformation(USER);
        assertEq(aliDebt, 500 ether);

        // Ali must have 0.56 WETH collateral remaining
        assertEq(
            engine.getCollateralBalanceOfUser(USER, address(weth)),
            0.56 ether
        );

        // Ahmed must have received 0.44 WETH
        assertEq(
            weth.balanceOf(LIQUIDATOR),
            STARTING_BALANCE - 2 ether + 0.44 ether
        );

        // Ahmed must have 100 DSC remaining
        assertEq(dsc.balanceOf(LIQUIDATOR), 100 ether);

        // Total supply must decrease by 400 DSC
        assertEq(dsc.totalSupply(), 1000 ether);
    }

    function testCannotLiquidateHealthyUser() public {
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.mintDsc(500 ether);

        vm.stopPrank();

        vm.startPrank(LIQUIDATOR);

        engine.depositCollateral(address(weth), 2 ether);
        engine.mintDsc(500 ether);

        dsc.approve(address(engine), 500 ether);

        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorOk.selector);

        engine.liquidate(address(weth), USER, 100 ether);

        vm.stopPrank();
    }

    function testCannotLiquidateWithInsufficientDsc() public {
        // Ali deposits collateral and creates debt
        vm.startPrank(USER);

        engine.depositCollateral(address(weth), 1 ether);
        engine.mintDsc(900 ether);

        vm.stopPrank();

        // ETH price drops
        ethUsdPriceFeed.updateAnswer(1000e8);

        // Ahmed deposits collateral but mints only 100 DSC
        vm.startPrank(LIQUIDATOR);

        engine.depositCollateral(address(weth), 2 ether);
        engine.mintDsc(100 ether);

        dsc.approve(address(engine), 100 ether);

        // Ahmed tries to repay 400 DSC but owns only 100
        vm.expectRevert();

        engine.liquidate(address(weth), USER, 400 ether);

        vm.stopPrank();
    }
}

// ==========================================
// INVARIANT TEST
// ==========================================

contract StablecoinInvariantTest is Test {
    MockERC20 private token;
    MockV3Aggregator private priceFeed;
    DecentralizedStableCoin private dsc;
    DSCEngine private engine;
    DepositHandler private handler;

    function setUp() public {
        token = new MockERC20("Wrapped Ether", "WETH", 18);
        priceFeed = new MockV3Aggregator(8, 2000e8);

        dsc = new DecentralizedStableCoin();

        address[] memory tokens = new address[](1);
        tokens[0] = address(token);

        address[] memory feeds = new address[](1);
        feeds[0] = address(priceFeed);

        engine = new DSCEngine(tokens, feeds, address(dsc));

        dsc.transferOwnership(address(engine));

        handler = new DepositHandler(engine, token);

        targetContract(address(handler));
    }

    function invariantEngineCollateralMatchesRecordedDeposits() public view {
        uint256 recorded = engine.getCollateralBalanceOfUser(
            address(handler),
            address(token)
        );

        uint256 actual = token.balanceOf(address(engine));

        assertEq(actual, recorded);
    }
}
