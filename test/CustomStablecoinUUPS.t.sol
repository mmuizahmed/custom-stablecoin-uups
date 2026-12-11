// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/CustomStablecoin.sol";

contract MockCollateral {
    string public name = "Wrapped Ether";
    string public symbol = "WETH";
    uint8 public decimals = 18;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function mint(address to, uint256 value) public {
        totalSupply += value;
        balanceOf[to] += value;
        emit Transfer(address(0), to, value);
    }

    function transfer(address to, uint256 value) public returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) public returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) public returns (bool) {
        require(allowance[from][msg.sender] >= value, "allowance too low");
        allowance[from][msg.sender] -= value;
        _transfer(from, to, value);
        return true;
    }

    function _transfer(address from, address to, uint256 value) internal {
        require(balanceOf[from] >= value, "not enough balance");
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }
}

contract CustomStablecoinUUUPSTest is Test {
    MockCollateral collateral;
    StableCoin msc;
    ERC1967Proxy proxy;
    EngineV1 engine;
    address user = makeAddr("user");
    address treasury = makeAddr("treasury");

    function setUp() public {
        collateral = new MockCollateral();
        msc = new StableCoin();
        EngineV1 v1 = new EngineV1();
        bytes memory initData = abi.encodeCall(
            EngineV1.initialize, (address(this), address(collateral), address(msc), treasury)
        );
        proxy = new ERC1967Proxy(address(v1), initData);
        engine = EngineV1(address(proxy));
        msc.setEngine(address(proxy));
        collateral.mint(user, 10 ether);
    }

    function testV1FeeFreePositionThenUpgradeToV2WithFee() public {
        vm.startPrank(user);
        collateral.approve(address(proxy), 10 ether);
        engine.depositCollateral(10 ether);
        engine.mint(5000 ether);
        vm.stopPrank();
        assertEq(engine.version(), 1);
        assertEq(msc.balanceOf(user), 5000 ether);
        assertEq(msc.balanceOf(treasury), 0);

        EngineV2 v2 = new EngineV2();
        engine.upgradeTo(address(v2));
        assertEq(engine.version(), 2);
        assertEq(proxy.implementation(), address(v2));
        assertEq(engine.collateralOf(user), 10 ether);
        assertEq(engine.debtOf(user), 5000 ether);

        vm.prank(user);
        engine.mint(1000 ether);
        assertEq(engine.debtOf(user), 6000 ether);
        assertEq(msc.balanceOf(user), 5000 ether + 999 ether);
        assertEq(msc.balanceOf(treasury), 1 ether);
    }

    function testOnlyOwnerCanUpgrade() public {
        EngineV2 v2 = new EngineV2();
        vm.prank(user);
        vm.expectRevert("only owner can upgrade");
        engine.upgradeTo(address(v2));
    }
}
