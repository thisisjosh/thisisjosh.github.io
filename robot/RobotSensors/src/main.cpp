#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <Arduino.h>

// Unique IDs for the BLE Service and Characteristic
// (These must match the UUIDs in your web app's JavaScript)
#define SERVICE_UUID        "19b10000-e8f2-537e-4f6c-d104768a1214"
#define CHARACTERISTIC_UUID "19b10001-e8f2-537e-4f6c-d104768a1214"

BLEServer* pServer = NULL;
BLECharacteristic* pCharacteristic = NULL;
bool deviceConnected = false;
bool oldDeviceConnected = false;

// ESP32 Touch Pins (You can change these based on your specific ESP32 board)
const int touchPin1 = 32;  // T9
const int touchPin2 = 33; // T8
const int touchPin3 = 27; // T7
const int touchPin4 = 14; // T6
const int touchPin5 = 13; // T4

// Expand the array from 3 to 5 bytes[cite: 2]
uint8_t sensorData[5] = {0, 0, 0, 0, 0};

// Touch threshold: A lower number means touched. 
// You may need to adjust this depending on the length of your wires!
const int TOUCH_THRESHOLD = 40; 

// Array to hold the 5 bytes of data being sent to the iPad
// uint8_t sensorData[5] = {0, 0, 0, 0, 0}; // Already defined above, so this line can be removed

// Callbacks to handle the iPad connecting and disconnecting
class MyServerCallbacks: public BLEServerCallbacks {
    void onConnect(BLEServer* pServer) {
      deviceConnected = true;
      Serial.println("iPad Connected!");
    };

    void onDisconnect(BLEServer* pServer) {
      deviceConnected = false;
      Serial.println("iPad Disconnected.");
    }
};

void setup() {
  Serial.begin(9600);

  // Initialize the BLE device
  BLEDevice::init("ROBOT_SUIT");
  
  // Create the BLE Server
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new MyServerCallbacks());

  // Create the BLE Service
  BLEService *pService = pServer->createService(SERVICE_UUID);

  // Create a BLE Characteristic with Notify properties
  pCharacteristic = pService->createCharacteristic(
                      CHARACTERISTIC_UUID,
                      BLECharacteristic::PROPERTY_READ   |
                      BLECharacteristic::PROPERTY_NOTIFY
                    );

  // Add the BLE2902 descriptor required for notifications
  pCharacteristic->addDescriptor(new BLE2902());

  // Start the service
  pService->start();

  // Start advertising so the iPad can find it
  BLEAdvertising *pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(SERVICE_UUID);
  
  // 1. CHANGE TO TRUE: This allows the ESP32 to send the "ROBOT_SUIT" name!
  pAdvertising->setScanResponse(true); 
  
  // 2. iOS/Apple specifically looks for these two parameters to establish a stable BLE connection
  pAdvertising->setMinPreferred(0x06);  
  pAdvertising->setMinPreferred(0x12); 
  
  BLEDevice::startAdvertising();
  Serial.println("Waiting for a client connection to notify...");
}

  void loop() {
    if (deviceConnected) {
      // Read the capacitive touch pins
      int t1 = touchRead(touchPin1);
      int t2 = touchPin2 == -1 ? 0 : touchRead(touchPin2); // some boards have varying pinouts
      int t3 = touchPin3 == -1 ? 0 : touchRead(touchPin3);
      int t4 = touchPin4 == -1 ? 0 : touchRead(touchPin4);
      int t5 = touchPin5 == -1 ? 0 : touchRead(touchPin5);

      // Convert raw touch values to a simple 1 (touched) or 0 (not touched)
      sensorData[0] = (t1 < TOUCH_THRESHOLD) ? 1 : 0; // Core Color / Speed
      sensorData[1] = (t2 < TOUCH_THRESHOLD) ? 1 : 0; // Waveform Surge
      sensorData[2] = (t3 < TOUCH_THRESHOLD) ? 1 : 0; // Screen Glitch
      sensorData[3] = (t4 < TOUCH_THRESHOLD) ? 1 : 0; // Touch 6
      sensorData[4] = (t5 < TOUCH_THRESHOLD) ? 1 : 0; // Touch 4

      // Send the data via Bluetooth
      pCharacteristic->setValue(sensorData, 5);
      pCharacteristic->notify();

      // Print to serial monitor for debugging
      Serial.printf("T1: %d | T2: %d | T3: %d | T4: %d | T5: %d -> Sent: [%d, %d, %d, %d, %d]\n", t1, t2, t3, t4, t5, sensorData[0], sensorData[1], sensorData[2], sensorData[3], sensorData[4]);
      
      // Throttle updates to ~12.5 times a second to prevent overwhelming the old iPad
      delay(80); 
    }

    // Handle disconnecting
    if (!deviceConnected && oldDeviceConnected) {
        delay(500); // give the bluetooth stack the chance to get things ready
        pServer->startAdvertising(); // restart advertising
        Serial.println("Restarted Advertising");
        oldDeviceConnected = deviceConnected;
    }
    
    // Handle connecting
    if (deviceConnected && !oldDeviceConnected) {
        oldDeviceConnected = deviceConnected;
    }
  }