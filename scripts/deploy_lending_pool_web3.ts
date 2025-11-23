// 部署借贷协议完整脚本（使用 Web3.js）
// 部署顺序：InterestRateModel -> PriceOracle -> RandomNumberGenerator -> LendingPool

import { deploy } from './web3-lib'

interface DeploymentResult {
  interestRateModel: string;
  priceOracle: string;
  randomGenerator: string;
  lendingPool: string;
}

(async () => {
  try {
    console.log('开始部署借贷协议...\n');

    // 1. 部署利率模型合约
    console.log('1. 部署 InterestRateModel...');
    const interestRateModel = await deploy('InterestRateModel', [], undefined, 3000000);
    console.log(`   ✓ InterestRateModel 地址: ${interestRateModel.address}\n`);

    // 2. 部署价格预言机合约
    console.log('2. 部署 PriceOracle...');
    const priceOracle = await deploy('PriceOracle', [], undefined, 3000000);
    console.log(`   ✓ PriceOracle 地址: ${priceOracle.address}\n`);

    // 3. 部署随机数生成器合约
    console.log('3. 部署 RandomNumberGenerator...');
    const randomGenerator = await deploy('RandomNumberGenerator', [], undefined, 2000000);
    console.log(`   ✓ RandomNumberGenerator 地址: ${randomGenerator.address}\n`);

    // 4. 部署核心借贷池合约
    console.log('4. 部署 LendingPool...');
    const lendingPool = await deploy('LendingPool', [
      interestRateModel.address,
      priceOracle.address,
      randomGenerator.address
    ], undefined, 5000000); // LendingPool 合约较大，需要更多 gas
    console.log(`   ✓ LendingPool 地址: ${lendingPool.address}\n`);

    // 输出部署结果
    const deploymentInfo: DeploymentResult = {
      interestRateModel: interestRateModel.address,
      priceOracle: priceOracle.address,
      randomGenerator: randomGenerator.address,
      lendingPool: lendingPool.address
    };

    console.log('========================================');
    console.log('部署完成！合约地址：');
    console.log('========================================');
    console.log(JSON.stringify(deploymentInfo, null, 2));
    console.log('========================================\n');

    console.log('提示：请保存以上地址信息，用于前端集成。');

  } catch (e) {
    console.error('部署失败:', e.message);
    console.error(e);
  }
})()

