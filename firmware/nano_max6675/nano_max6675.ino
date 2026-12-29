// Чтение двух модулей MAX6675 (термопары типа K) на Arduino Nano по аппаратному SPI.
// Пины: SCK=D13, SO(MISO)=D12 (рекомендуется pull-up 4.7 кОм к 5V), CS1=D10, CS2=D9.
// Протокол (115200 8N1): SEQ,MS,T1,S1,T2,S2\n каждые 250 мс.

#include <SPI.h>

namespace {

constexpr uint8_t PIN_CS1 = 10;  // Аппаратный SS AVR: обязан оставаться OUTPUT/HIGH.
constexpr uint8_t PIN_CS2 = 9;
constexpr uint32_t SERIAL_BAUD = 115200UL;
constexpr uint32_t SAMPLE_INTERVAL_MS = 250UL;  // > t_CONV max (220 мс) MAX6675.
const SPISettings MAX6675_SPI_SETTINGS(1000000UL, MSBFIRST, SPI_MODE0);

enum class SensorStatus : uint8_t {
  Ok = 0,
  Open = 1,
  NoComm = 2
};

struct Max6675Reading {
  SensorStatus status;
  int16_t quarterC;  // Температура в шагах по 0.25 °C (0..4095).
};

uint32_t g_lastSampleMs = 0;
uint32_t g_seq = 0;

const char* statusText(SensorStatus st) {
  switch (st) {
    case SensorStatus::Ok:
      return "OK";
    case SensorStatus::Open:
      return "OPEN";
    case SensorStatus::NoComm:
      return "NO_COMM";
  }
  return "NO_COMM";
}

Max6675Reading readMax6675(uint8_t csPin) {
  SPI.beginTransaction(MAX6675_SPI_SETTINGS);
  digitalWrite(csPin, LOW);
  delayMicroseconds(2);
  uint16_t frame = static_cast<uint16_t>(SPI.transfer(0x00)) << 8;
  frame |= static_cast<uint16_t>(SPI.transfer(0x00));
  digitalWrite(csPin, HIGH);
  SPI.endTransaction();

  Max6675Reading out;
  out.quarterC = 0;

  // 0xFFFF — нет ответа при pull-up на MISO; D15 у MAX6675 всегда 0 (фиктивный знак).
  // 0x0000 не считаем ошибкой, так как это валидный кадр при ровно 0.00 °C.
  if (frame == 0xFFFFu || (frame & 0x8000u) != 0u) {
    out.status = SensorStatus::NoComm;
    return out;
  }
  if ((frame & 0x0004u) != 0u) {
    out.status = SensorStatus::Open;
    return out;
  }

  out.quarterC = static_cast<int16_t>((frame >> 3) & 0x0FFFu);
  out.status = SensorStatus::Ok;
  return out;
}

void printQuarterC(int16_t quarterC) {
  const int16_t whole = quarterC / 4;
  const int16_t frac = (quarterC % 4) * 25;
  Serial.print(whole);
  Serial.print('.');
  if (frac < 10) {
    Serial.print('0');
  }
  Serial.print(frac);
}

void emitSample(uint32_t seq, uint32_t nowMs, const Max6675Reading& r1, const Max6675Reading& r2) {
  Serial.print(seq);
  Serial.print(',');
  Serial.print(nowMs);
  Serial.print(',');
  if (r1.status == SensorStatus::Ok) {
    printQuarterC(r1.quarterC);
  }
  Serial.print(',');
  Serial.print(statusText(r1.status));
  Serial.print(',');
  if (r2.status == SensorStatus::Ok) {
    printQuarterC(r2.quarterC);
  }
  Serial.print(',');
  Serial.println(statusText(r2.status));
}

}  // namespace

void setup() {
  pinMode(PIN_CS1, OUTPUT);
  pinMode(PIN_CS2, OUTPUT);
  digitalWrite(PIN_CS1, HIGH);
  digitalWrite(PIN_CS2, HIGH);

  SPI.begin();
  Serial.begin(SERIAL_BAUD);
  Serial.println("# NANO-MAX6675 v1");

  // Первое чтение выполняем через полный интервал преобразования после старта.
  g_lastSampleMs = millis();
}

void loop() {
  const uint32_t nowMs = millis();
  if (nowMs - g_lastSampleMs < SAMPLE_INTERVAL_MS) {
    return;
  }
  // Отсчёт ведём от фактического момента опроса, чтобы не сбрасывать АЦП чаще 250 мс.
  g_lastSampleMs = nowMs;

  const Max6675Reading r1 = readMax6675(PIN_CS1);
  const Max6675Reading r2 = readMax6675(PIN_CS2);
  emitSample(g_seq, nowMs, r1, r2);
  g_seq++;
}
