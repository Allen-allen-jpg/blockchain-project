// 快速部署脚本 - 在浏览器控制台运行
// 适用于 Remix IDE 或浏览器环境

// 使用说明：
// 1. 在 Remix IDE 中编译合约
// 2. 连接 MetaMask
// 3. 在浏览器控制台粘贴并运行此脚本
// 4. 调用 deployAll() 函数

async function deployContract(contractName, constructorArgs = [], gasLimit = null) {
    console.log(`\n开始部署 ${contractName}...`);
    
    // 从 Remix artifacts 获取合约信息
    const artifactPath = `contracts/artifacts/${contractName}.json`;
    let artifact;
    
    try {
        // 在 Remix IDE 中
        if (typeof remix !== 'undefined') {
            const fileContent = await remix.call('fileManager', 'getFile', artifactPath);
            artifact = JSON.parse(fileContent);
        } else {
            // 在浏览器中，需要先加载文件
            const response = await fetch(artifactPath);
            artifact = await response.json();
        }
    } catch (error) {
        console.error(`无法加载合约文件: ${error.message}`);
        return null;
    }
    
    if (!window.ethereum) {
        console.error('请安装 MetaMask');
        return null;
    }
    
    const provider = new ethers.providers.Web3Provider(window.ethereum);
    const signer = provider.getSigner();
    
    try {
        const factory = new ethers.ContractFactory(
            artifact.abi,
            artifact.bytecode,
            signer
        );
        
        const deployOptions = {};
        if (gasLimit) {
            deployOptions.gasLimit = gasLimit;
        }
        
        const contract = await factory.deploy(...constructorArgs, deployOptions);
        console.log(`  ${contractName} 部署中... 交易哈希: ${contract.deployTransaction.hash}`);
        
        await contract.deployed();
        console.log(`  ✓ ${contractName} 部署成功!`);
        console.log(`  地址: ${contract.address}`);
        console.log(`  Explorer: https://sepolia.etherscan.io/address/${contract.address}`);
        
        return {
            name: contractName,
            address: contract.address,
            contract: contract
        };
    } catch (error) {
        console.error(`  ✗ ${contractName} 部署失败:`, error.message);
        return null;
    }
}

async function deployAll() {
    console.log('========================================');
    console.log('开始部署借贷协议所有合约');
    console.log('========================================\n');
    
    const results = {};
    
    // 1. 部署 InterestRateModel
    const interestRateModel = await deployContract('InterestRateModel', []);
    if (!interestRateModel) {
        console.error('InterestRateModel 部署失败，停止部署');
        return;
    }
    results.interestRateModel = interestRateModel.address;
    
    // 2. 部署 PriceOracle
    const priceOracle = await deployContract('PriceOracle', []);
    if (!priceOracle) {
        console.error('PriceOracle 部署失败，停止部署');
        return;
    }
    results.priceOracle = priceOracle.address;
    
    // 3. 部署 RandomNumberGenerator
    const randomGenerator = await deployContract('RandomNumberGenerator', []);
    if (!randomGenerator) {
        console.error('RandomNumberGenerator 部署失败，停止部署');
        return;
    }
    results.randomGenerator = randomGenerator.address;
    
    // 4. 部署 LendingPool
    const lendingPool = await deployContract(
        'LendingPool',
        [
            interestRateModel.address,
            priceOracle.address,
            randomGenerator.address
        ],
        5000000 // 增加 gas limit
    );
    if (!lendingPool) {
        console.error('LendingPool 部署失败');
        return;
    }
    results.lendingPool = lendingPool.address;
    
    // 输出结果
    console.log('\n========================================');
    console.log('部署完成！合约地址：');
    console.log('========================================');
    console.log(JSON.stringify(results, null, 2));
    console.log('========================================\n');
    
    // 生成配置代码
    console.log('复制以下代码到 frontend/contract-config.js:');
    console.log('----------------------------------------');
    console.log(`export const CONTRACT_ADDRESSES = {
  sepolia: {
    interestRateModel: '${results.interestRateModel}',
    priceOracle: '${results.priceOracle}',
    randomGenerator: '${results.randomGenerator}',
    lendingPool: '${results.lendingPool}'
  }
};`);
    console.log('----------------------------------------\n');
    
    return results;
}

// 导出函数（如果在模块环境中）
if (typeof module !== 'undefined' && module.exports) {
    module.exports = { deployContract, deployAll };
}

// 使用说明
console.log(`
========================================
快速部署脚本已加载
========================================

使用方法：
1. 确保已连接 MetaMask
2. 确保合约已编译
3. 运行: deployAll()

单独部署：
  deployContract('InterestRateModel', [])
  deployContract('PriceOracle', [])
  deployContract('RandomNumberGenerator', [])
  deployContract('LendingPool', [interestRateModel, priceOracle, randomGenerator], 5000000)

注意：需要先加载 ethers.js 库
`);

