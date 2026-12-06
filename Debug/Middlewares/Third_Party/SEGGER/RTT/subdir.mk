################################################################################
# Automatically-generated file. Do not edit!
# Toolchain: GNU Tools for STM32 (14.3.rel1)
################################################################################

# Add inputs and outputs from these tool invocations to the build variables 
C_SRCS += \
../Middlewares/Third_Party/SEGGER/RTT/SEGGER_RTT.c 

OBJS += \
./Middlewares/Third_Party/SEGGER/RTT/SEGGER_RTT.o 

C_DEPS += \
./Middlewares/Third_Party/SEGGER/RTT/SEGGER_RTT.d 


# Each subdirectory must supply rules for building sources it contributes
Middlewares/Third_Party/SEGGER/RTT/%.o Middlewares/Third_Party/SEGGER/RTT/%.su Middlewares/Third_Party/SEGGER/RTT/%.cyclo: ../Middlewares/Third_Party/SEGGER/RTT/%.c Middlewares/Third_Party/SEGGER/RTT/subdir.mk
	arm-none-eabi-gcc "$<" -mcpu=cortex-m4 -std=gnu11 -g3 -DDEBUG -DUSE_FULL_LL_DRIVER -DUSE_HAL_DRIVER -DSTM32F446xx -c -I../Middlewares/Third_Party/SEGGER/Config -I../Middlewares/Third_Party/SEGGER/FreeRTOS -I../Middlewares/Third_Party/SEGGER/RTT -I../Middlewares/Third_Party/SEGGER/SEGGER -I../Middlewares/Third_Party/SEGGER/SYSVIEW -I../Core/Inc -I../Drivers/STM32F4xx_HAL_Driver/Inc -I../Drivers/STM32F4xx_HAL_Driver/Inc/Legacy -I../Drivers/CMSIS/Device/ST/STM32F4xx/Include -I../Drivers/CMSIS/Include -I../Middlewares/Third_Party/FreeRTOS/Source/include -I../Middlewares/Third_Party/FreeRTOS/Source/CMSIS_RTOS_V2 -I../Middlewares/Third_Party/FreeRTOS/Source/portable/GCC/ARM_CM4F -O0 -ffunction-sections -fdata-sections -Wall -fstack-usage -fcyclomatic-complexity -ftls-model=local-exec -MMD -MP -MF"$(@:%.o=%.d)" -MT"$@" --specs=nano.specs -mfpu=fpv4-sp-d16 -mfloat-abi=hard -mthumb -o "$@"

clean: clean-Middlewares-2f-Third_Party-2f-SEGGER-2f-RTT

clean-Middlewares-2f-Third_Party-2f-SEGGER-2f-RTT:
	-$(RM) ./Middlewares/Third_Party/SEGGER/RTT/SEGGER_RTT.cyclo ./Middlewares/Third_Party/SEGGER/RTT/SEGGER_RTT.d ./Middlewares/Third_Party/SEGGER/RTT/SEGGER_RTT.o ./Middlewares/Third_Party/SEGGER/RTT/SEGGER_RTT.su

.PHONY: clean-Middlewares-2f-Third_Party-2f-SEGGER-2f-RTT

