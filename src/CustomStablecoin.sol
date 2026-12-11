// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ICollateral {
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}

contract ERC1967Proxy {
    bytes32 internal constant IMPLEMENTATION_SLOT =
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    constructor(address implAddress, bytes memory data) {
        require(implAddress != address(0), "zero implementation");
        assembly {
            sstore(IMPLEMENTATION_SLOT, implAddress)
        }
        if (data.length > 0) {
            (bool success,) = implAddress.delegatecall(data);
            require(success, "initialize failed");
        }
    }

    function implementation() public view returns (address impl) {
        assembly {
            impl := sload(IMPLEMENTATION_SLOT)
        }
    }

    fallback() external payable {
        address impl = implementation();
        assembly {
            calldatacopy(0, 0, calldatasize())
            let success := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch success
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }

    receive() external payable {}
}

contract StableCoin {
    string public name = "Muiz Stablecoin";
    string public symbol = "MSC";
    uint8 public decimals = 18;
    uint256 public totalSupply;
    address public engine;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function setEngine(address _engine) public {
        require(engine == address(0), "engine already set");
        engine = _engine;
    }

    function mint(address to, uint256 value) public {
        require(msg.sender == engine, "only engine");
        totalSupply += value;
        balanceOf[to] += value;
        emit Transfer(address(0), to, value);
    }

    function burn(address from, uint256 value) public {
        require(msg.sender == engine, "only engine");
        require(balanceOf[from] >= value, "not enough balance");
        balanceOf[from] -= value;
        totalSupply -= value;
        emit Transfer(from, address(0), value);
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

contract EngineV1 {
    bytes32 internal constant IMPLEMENTATION_SLOT =
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    address public owner;
    ICollateral public collateralToken;
    StableCoin public stablecoin;
    address public treasury;
    bool private initialized;

    uint256 public constant COLLATERAL_PRICE = 2000;
    mapping(address => uint256) public collateralOf;
    mapping(address => uint256) public debtOf;

    event CollateralDeposited(address indexed user, uint256 amount);
    event Minted(address indexed user, uint256 amount, uint256 fee);
    event Upgraded(address newImplementation);

    function initialize(address _owner, address _collateral, address _stablecoin, address _treasury)
        public
    {
        require(!initialized, "already initialized");
        initialized = true;
        owner = _owner;
        collateralToken = ICollateral(_collateral);
        stablecoin = StableCoin(_stablecoin);
        treasury = _treasury;
    }

    function version() public pure virtual returns (uint256) {
        return 1;
    }

    function depositCollateral(uint256 amount) public {
        require(amount > 0, "zero amount");
        collateralOf[msg.sender] += amount;
        require(collateralToken.transferFrom(msg.sender, address(this), amount), "transfer failed");
        emit CollateralDeposited(msg.sender, amount);
    }

    function healthFactor(address user) public view returns (uint256) {
        if (debtOf[user] == 0) return type(uint256).max;
        uint256 valueUsd = collateralOf[user] * COLLATERAL_PRICE;
        return ((valueUsd * 50 / 100) * 1e18) / debtOf[user];
    }

    function mint(uint256 amount) public virtual {
        require(amount > 0, "zero amount");
        debtOf[msg.sender] += amount;
        require(healthFactor(msg.sender) >= 1e18, "health factor too low");
        stablecoin.mint(msg.sender, amount);
        emit Minted(msg.sender, amount, 0);
    }

    function upgradeTo(address newImplementation) public {
        require(msg.sender == owner, "only owner can upgrade");
        require(newImplementation != address(0), "zero implementation");
        assembly {
            sstore(IMPLEMENTATION_SLOT, newImplementation)
        }
        emit Upgraded(newImplementation);
    }
}

contract EngineV2 is EngineV1 {
    uint256 public constant MINT_FEE = 1 ether;

    function version() public pure override returns (uint256) {
        return 2;
    }

    function mint(uint256 amount) public override {
        require(amount > MINT_FEE, "amount must be more than $1 fee");
        debtOf[msg.sender] += amount;
        require(healthFactor(msg.sender) >= 1e18, "health factor too low");
        stablecoin.mint(msg.sender, amount - MINT_FEE);
        stablecoin.mint(treasury, MINT_FEE);
        emit Minted(msg.sender, amount, MINT_FEE);
    }
}
