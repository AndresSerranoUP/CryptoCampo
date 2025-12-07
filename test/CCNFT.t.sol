// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {BUSD} from "../src/BUSD.sol";
import {CCNFT} from "../src/CCNFT.sol";

// Definición del contrato de prueba CCNFTTest que hereda de Test. 
// Declaración de direcciones y dos instancias de contratos (BUSD y CCNFT).
contract CCNFTTest is Test {
    address deployer;
    address c1;
    address c2;
    address funds;
    address fees;
    BUSD busd;
    CCNFT ccnft;

// Ejecución antes de cada prueba. 
// Inicializar las direcciones y desplgar las instancias de BUSD y CCNFT.
    function setUp() public {
        deployer = address(this);
        c1 = address(0x1);
        c2 = address(0x2);
        funds = address(0x3);
        fees  = address(0x4);

        busd = new BUSD();
        ccnft = new CCNFT();

        // Config inicial del CCNFT (owner = este contrato de test)
        ccnft.setFundsToken(address(busd));
        ccnft.setFundsCollector(funds);
        ccnft.setFeesCollector(fees);
        ccnft.setMaxValueToRaise(1_000_000 ether);
        ccnft.addValidValues(100 ether);

        // Pongo valores por defecto de fees. Se pueden modificar luego
        ccnft.setBuyFee(1000);    // 10%
        ccnft.setTradeFee(500);   // 5%

        // Fondos para los Collector (desde el deployer, que recibe el mint inicial)
        uint256 fondosIniciales = 1_000_000 ether;
        busd.transfer(funds, fondosIniciales);

        // fundsCollector autoriza al contrato CCNFT a mover sus BUSD (para claim)
        vm.prank(funds);
        busd.approve(address(ccnft), type(uint256).max);
    }

// Funcion propia para probar la compra de NFTs. 
// Simula la compra por parte de c1 y verifica los resultados esperados.
    function testBuySucceeds() public {
        uint256 value = 1 ether;
        uint256 amount = 2;
        uint16 feeBps = 1000;  // 10% 

        // Configuración necesaria para poder hacer el buy y las validaciones.
        ccnft.setBuyFee(feeBps);
        ccnft.addValidValues(value);

        uint256 currentFunds = busd.balanceOf(funds);

        uint256 price = value * amount;
        uint256 fee   = (price * feeBps) / 10000;
        uint256 totalCost = price + fee;

        // Le damos BUSD a c1 y aprobamos al contrato CCNFT
        busd.transfer(c1, totalCost);
        vm.prank(c1);
        busd.approve(address(ccnft), totalCost);

        // c1 compra
        vm.prank(c1);
        ccnft.buy(value, amount);

        // verificaciones
        //assertEq(ccnft.totalValue(), price);
        // el comprador tiene tokens mintados (ownerOf etc.) — comprobar balanceOf
        assertEq(ccnft.balanceOf(c1), amount, "c1 deberia tener n(Amount) cantidad de NFT");
        assertEq(ccnft.ownerOf(0), c1, "c1 deberia ser owner del token 0");
        // cobro al fundsCollector y feesCollector
        assertEq(busd.balanceOf(funds), currentFunds + price, "fondos incorrectos en fundsCollector");
        assertEq(busd.balanceOf(fees), fee, "fees incorrectas en feesCollector");
        // c1 se queda sin saldo
        assertEq(busd.balanceOf(c1), 0, "c1 deberia quedarse sin saldo");

    }

// Prueba de "putOnSale" del contrato CCNFT.
// Simula que c1 compra un NFT y luego lo pone en venta. Verifica que el estado se actualice correctamente.
    function testPutOnSaleMarksTokenOnSale() public {
        uint256 value = 100 ether;
        uint256 amount = 1;
        uint256 salePrice = 150 ether;

        // Preparo BUSD para que c1 pueda comprar
        uint256 buyTotal = value * amount
            + (value * amount * ccnft.buyFee()) / 10000;
        busd.transfer(c1, buyTotal);
        vm.prank(c1);
        busd.approve(address(ccnft), buyTotal);

        // c1 compra 1 NFT (tokenId 0)
        vm.prank(c1);
        ccnft.buy(value, amount);
        uint256 tokenId = 0;
        assertEq(ccnft.ownerOf(tokenId), c1);

        // c1 pone el token en venta
        vm.prank(c1);
        ccnft.putOnSale(tokenId, salePrice);

        // Verifico el estado de venta
        (bool onSale, uint256 storedPrice) = ccnft.tokensOnSale(tokenId);
        assertTrue(onSale, "El token debe estar marcado en venta");
        assertEq(storedPrice, salePrice, "El precio almacenado debe coincidir");
    }

// Prueba de "trade" del contrato CCNFT.
// Simula la compra de un NFT en venta por parte de c2 y verifica los resultados esperados.
    function testTradeTransfersNFTAndPaysSellerAndFee() public {
        uint256 value = 100 ether;
        uint256 amount = 1;
        uint256 salePrice = 150 ether;

        //  c1 compra el NFT 
        uint256 buyTotal = value * amount
            + (value * amount * ccnft.buyFee()) / 10000;
        busd.transfer(c1, buyTotal);
        vm.prank(c1);
        busd.approve(address(ccnft), buyTotal);

        vm.prank(c1);
        ccnft.buy(value, amount);
        uint256 tokenId = 0;

        // c1 lo pone en venta
        vm.prank(c1);
        ccnft.putOnSale(tokenId, salePrice);

        uint16 tradeFeeBps = ccnft.tradeFee();
        uint256 feeAmount = (salePrice * tradeFeeBps) / 10000;
        uint256 totalTradeCost = salePrice + feeAmount;

        // --- c2 compra el NFT en trade ---
        busd.transfer(c2, totalTradeCost);
        vm.prank(c2);
        busd.approve(address(ccnft), totalTradeCost);

        uint256 sellerBalanceBefore = busd.balanceOf(c1);
        uint256 feesBalanceBefore   = busd.balanceOf(fees);

        vm.prank(c2);
        ccnft.trade(tokenId);

        // Verifico balances y propiedad
        assertEq(ccnft.ownerOf(tokenId), c2, "El NFT debe quedar en manos de c2");
        assertEq(busd.balanceOf(c1), sellerBalanceBefore + salePrice, "c1 debe recibir el precio de venta");
        assertEq(busd.balanceOf(c2), 0, "c2 paga todo el costo");
        assertEq(busd.balanceOf(fees), feesBalanceBefore + feeAmount, "feesCollector debe recibir la fee");

        (bool onSaleAfter, uint256 priceAfter) = ccnft.tokensOnSale(tokenId);
        assertFalse(onSaleAfter, "El token ya no debe estar en venta");
        assertEq(priceAfter, 0, "El precio en tokensOnSale debe resetearse a 0");
    }

// Prueba de "claim" del contrato CCNFT.
// Simula que c1 compra 2 NFTs y luego los reclama, verificando que se quemen y se pague correctamente.
    function testClaimBurnsTokensAndPaysHolder() public {
        uint256 value  = 100 ether;
        uint256 amount = 2;

        // Ajusto profitToPay (ganancia sobre el valor reclamado)
        ccnft.setProfitToPay(1000); // 10% en basis points
        uint32 profitBps = ccnft.profitToPay();

        // --- c1 compra 2 NFTs ---
        uint256 price = value * amount;
        uint256 buyTotal = price + (price * ccnft.buyFee()) / 10000;

        busd.transfer(c1, buyTotal);
        vm.prank(c1);
        busd.approve(address(ccnft), buyTotal);

        vm.prank(c1);
        ccnft.buy(value, amount);

        uint256[] memory tokenIds = new uint256[](2);
        tokenIds[0] = 0;
        tokenIds[1] = 1;

        uint256 c1BalanceBefore = busd.balanceOf(c1);
        uint256 expectedClaim = price + (price * profitBps) / 10000;

        // --- c1 reclama sus tokens ---
        vm.prank(c1);
        ccnft.claim(tokenIds);

        // Recibe valor + ganancia
        assertEq(
            busd.balanceOf(c1),
            c1BalanceBefore + expectedClaim,
            "c1 debe recibir valor + profit"
        );

        // Los NFTs se queman
        assertEq(ccnft.balanceOf(c1), 0, "c1 no debe conservar NFTs");
        assertEq(ccnft.values(0), 0, "El valor del token 0 debe resetearse");
        assertEq(ccnft.values(1), 0, "El valor del token 1 debe resetearse");

        // totalValue disminuye correctamente
        assertEq(ccnft.totalValue(), 0, "totalValue debe volver a 0");
    }


// Prueba de "setFundsCollector" del contrato CCNFT. 
// Llamar al método y despues verificar que el valor se haya establecido correctamente.
    function testSetFundsCollector() public {
        ccnft.setFundsCollector(funds);
        assertEq(ccnft.fundsCollector(), funds, "Funds collector debe coincidir");
    }

// Prueba de "setFeesCollector" del contrato CCNFT
// Verificar que el valor se haya establecido correctamente.
    function testSetFeesCollector() public {
        ccnft.setFeesCollector(fees);
        assertEq(ccnft.feesCollector(), fees, "Fees collector debe coincidir");
    }

// Prueba de "setProfitToPay" del contrato CCNFT
// Verificar que el valor se haya establecido correctamente.
    function testSetProfitToPay() public {
        uint32 nuevoProfit = 250; // 2.5% 
        ccnft.setProfitToPay(nuevoProfit);
        assertEq(ccnft.profitToPay(), nuevoProfit, "profitToPay debe coincidir");
    }

// Prueba de "setCanBuy" primero estableciéndolo en true y verificando que se establezca correctamente.
// Despues establecerlo en false verificando nuevamente.
    function testSetCanBuy() public {
        ccnft.setCanBuy(true);
        assertTrue(ccnft.canBuy(), "canBuy deberia ser true");

        ccnft.setCanBuy(false);
        assertFalse(ccnft.canBuy(), "canBuy deberia ser false");
    }

// Prueba de método "setCanTrade". Similar a "testSetCanBuy".
    function testSetCanTrade() public {
        ccnft.setCanTrade(false);
        assertFalse(ccnft.canTrade(), "canTrade deberia ser false");

        ccnft.setCanTrade(true);
        assertTrue(ccnft.canTrade(), "canTrade deberia ser true");
    }

// Prueba de método "setCanClaim". Similar a "testSetCanBuy".
    function testSetCanClaim() public {
        ccnft.setCanClaim(false);
        assertFalse(ccnft.canClaim(), "canClaim deberia ser false");

        ccnft.setCanClaim(true);
        assertTrue(ccnft.canClaim(), "canClaim deberia ser true");
    }

// Prueba de "setMaxValueToRaise" con diferentes valores.
// Verifica que se establezcan correctamente.
    function testSetMaxValueToRaise() public {
        uint256 primero = 1_000 ether;
        uint256 segundo = 5_000 ether;
        ccnft.setMaxValueToRaise(primero);
        assertEq(ccnft.maxValueToRaise(), primero);

        ccnft.setMaxValueToRaise(segundo);
        assertEq(ccnft.maxValueToRaise(), segundo);
    }

// Prueba de "addValidValues" añadiendo diferentes valores.
// Verificar que se hayan añadido correctamente.
    function testAddValidValues() public {
        uint256 v1 = 100;
        uint256 v2 = 200;

        ccnft.addValidValues(v1);
        ccnft.addValidValues(v2);

        assertTrue(ccnft.validValues(v1), "V1 debe ser valido");
        assertTrue(ccnft.validValues(v2), "V2 debe ser valido");
        assertFalse(ccnft.validValues(300), "300 no debe ser valido");
    }

// Prueba de "setMaxBatchCount".
// Verifica que el valor se haya establecido correctamente.
    function testSetMaxBatchCount() public {
        ccnft.setMaxBatchCount(10);
        assertEq(ccnft.maxBatchCount(), 10, "Max batch count debe ser 10");
        ccnft.setMaxBatchCount(20);
        assertEq(ccnft.maxBatchCount(), 20, "Max batch count debe ser 20");
        ccnft.setMaxBatchCount(5);
        assertNotEq(ccnft.maxBatchCount(), 20, "Max batch count no debe ser 20");
    }

// Prueba de "setBuyFee".
// Verificar que el valor se haya establecido correctamente.
    function testSetBuyFee() public {
        uint16 nuevaBuyFee = 300;
        ccnft.setBuyFee(nuevaBuyFee); // 3%
        assertEq(ccnft.buyFee(), nuevaBuyFee, "Buy fee no coincide, debe ser 300");

        nuevaBuyFee = 500;
        ccnft.setBuyFee(nuevaBuyFee); // 5%
        assertEq(ccnft.buyFee(), nuevaBuyFee, "Buy fee no coincide, debe ser 500");
    }

// Prueba de "setTradeFee".
// Verificar que el valor se haya establecido correctamente.
    function testSetTradeFee() public {
        uint16 nuevaTradeFee = 150; // 1.5%
        ccnft.setTradeFee(nuevaTradeFee); // 1.5%
        assertEq(ccnft.tradeFee(), nuevaTradeFee, "Trade fee no coincide, debe ser 150");

        nuevaTradeFee = 400;
        ccnft.setTradeFee(nuevaTradeFee); // 4%
        assertEq(ccnft.tradeFee(), nuevaTradeFee, "Trade fee no coincide, debe ser 400");
    }

// Prueba de que no se pueda comerciar cuando canTrade es false.
// Verificar que se lance un error esperado.
    function testCannotTradeWhenCanTradeIsFalse() public {
        ccnft.setCanTrade(false);
        vm.expectRevert(bytes("Cannot trade token at this time."));
        ccnft.trade(1);
    }

// Prueba que no se pueda comerciar con un token que no existe, incluso si canTrade es true. 
// Verificar que se lance un error esperado.
    function testCannotTradeWhenTokenDoesNotExist() public {
        ccnft.setCanTrade(true);
        vm.expectRevert(bytes("Token does not exist."));
        ccnft.trade(1);
    }
}
