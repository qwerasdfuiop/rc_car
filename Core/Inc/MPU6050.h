/*
 * MPU6050.h
 *
 *  Created on: Oct 6, 2022
 *      Author: mac
 */

#ifndef INC_MPU6050_H_
#define INC_MPU6050_H_

//#include <stdio.h>
#include "stm32f4xx.h"
#include "cmsis_os.h"

extern I2C_HandleTypeDef hi2c1;

void MPU6050_Init(void);
void MPU6050_Read_Accel(void);
void MPU6050_Read_Gyro(void);


extern int16_t Accel_X_RAW, Accel_Y_RAW, Accel_Z_RAW;
extern int16_t Gyro_X_RAW, Gyro_Y_RAW, Gyro_Z_RAW;
extern float Ax, Ay, Az;
extern float Gx, Gy, Gz;

extern osSemaphoreId_t accelDoneSemHandle;

extern volatile uint8_t accel_ok;

#endif /* INC_MPU6050_H_ */
