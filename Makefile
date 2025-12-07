-include .env

BUSD_CONTRACT_ADDRESS := 0x18a962Dd358d6005D0F207E2e5995829F1f3edC9
CCNFT_CONTRACT_ADDRESS := 0xAaa055DC38C5D02B7B69B99a6f7e7baC196BbdEF
INITIAL_SUPPLY := 1000000000000000000000000  # 1,000,000 BUSD with 18 decimals


NETWORK_ARGS := --rpc-url $(SEPOLIA_RPC_URL) --private-key $(PRIVATE_KEY) --broadcast

NETWORK_ARGS_CAST := --rpc-url $(SEPOLIA_RPC_URL) --private-key $(PRIVATE_KEY) --etherscan-api-key $(ES_API_KEY) 

NETWORK_ARGS_VERIFY := --rpc-url $(SEPOLIA_RPC_URL) --private-key $(PRIVATE_KEY) --etherscan-api-key $(ES_API_KEY) --broadcast --verify -vvvv 

NETWORK_ARGS_DEP_VERIFY := --rpc-url $(SEPOLIA_RPC_URL) --private-key $(PRIVATE_KEY) --etherscan-api-key $(ES_API_KEY) --broadcast --verify -vvvv 

NETWORK_ARGS_VERIFY := -vvvv --num-of-optimizations 200 --rpc-url $(SEPOLIA_RPC_URL) --etherscan-api-key $(ES_API_KEY) 

deployAndVerifyBUSDContract:
	@forge script script/DeployBUSD.s.sol:DeployBUSD $(NETWORK_ARGS_DEP_VERIFY)

deployAndVerifyCCNFTContract:
	@forge script script/DeployCCNFT.s.sol:DeployCCNFT $(NETWORK_ARGS_DEP_VERIFY)

verifyBUSDContract:
	@forge verify-contract $(NETWORK_ARGS_VERIFY) ${BUSD_CONTRACT_ADDRESS} src/BUSD.sol:BUSD

verifyCCNFTContract:
	@forge verify-contract $(NETWORK_ARGS_VERIFY) ${CCNFT_CONTRACT_ADDRESS} src/CCNFT.sol:CCNFT

addSpender:
	@cast send ${BUSD_CONTRACT_ADDRESS} "approve(address,uint256)" ${CCNFT_CONTRACT_ADDRESS} ${INITIAL_SUPPLY} $(NETWORK_ARGS_CAST)

buyNFTs:
	@cast send ${CCNFT_CONTRACT_ADDRESS} "buy(uint256,uint256)" 5000000000000000000 1 $(NETWORK_ARGS_CAST)

addValidValuesCCNFT:
	@cast send ${CCNFT_CONTRACT_ADDRESS} "addValidValues(uint256)" 10000000000000000000 $(NETWORK_ARGS_CAST)

addMaxValuesToRaiseCCNFT:
	@cast send ${CCNFT_CONTRACT_ADDRESS} "setMaxValueToRaise(uint256)" 1000000000000000000000 $(NETWORK_ARGS_CAST)

