import AVFoundation
import CoreMedia

enum live_metadata {
    static let info_key = "com.apple.quicktime.live-photo-info"
    static let info_type = "com.apple.quicktime.com.apple.quicktime.live-photo-info"
    static let still_time_key = "com.apple.quicktime.still-image-time"
    static let still_transform_key = "com.apple.quicktime.live-photo-still-image-transform"
    static let raw_type: UInt32 = 0
    static let int8_type: UInt32 = 0x41
    static let matrix_type: UInt32 = 0x53

    static func _00200_info_format() throws -> CMFormatDescription {
        var dims = Data()
        _00230_append(&dims, UInt32(1920))
        _00230_append(&dims, UInt32(1440))
        let setup = _00220_atom("cfgv", camera_setup) + _00220_atom("dims", dims)
        let key = _00222_key_name(info_key)
            + _00220_atom("dtyp", _00224_named_type(info_type))
            + _00220_atom("setu", setup)
            + _00220_atom("ctps", _00220_atom("dtyp", _00223_well_known(raw_type)))
        return try _00225_format(keys: _00221_atom(id: 1, key))
    }

    static func _00201_still_format() throws -> CMFormatDescription {
        let time = _00222_key_name(still_time_key) + _00220_atom("dtyp", _00223_well_known(int8_type))
        let transform = _00222_key_name(still_transform_key) + _00220_atom("dtyp", _00223_well_known(matrix_type))
        return try _00225_format(keys: _00221_atom(id: 1, time) + _00221_atom(id: 2, transform))
    }

    static func _00210_info_sample(_ format: CMFormatDescription, at time: CMTime, lasting duration: CMTime) throws -> CMSampleBuffer {
        try _00226_sample(_00221_atom(id: 1, camera_info), format: format, at: time, lasting: duration)
    }

    static func _00211_still_sample(_ format: CMFormatDescription, at time: CMTime) throws -> CMSampleBuffer {
        var identity = Data()
        for value in [1.0, 0, 0, 0, 1.0, 0, 0, 0, 1.0] { _00231_append(&identity, value) }
        let payload = _00221_atom(id: 1, Data([0xFF])) + _00221_atom(id: 2, identity)
        return try _00226_sample(payload, format: format, at: time, lasting: CMTime(value: 1, timescale: 600))
    }

    static func _00220_atom(_ type: String, _ payload: Data) -> Data {
        var data = Data()
        _00230_append(&data, UInt32(8 + payload.count))
        data.append(Data(type.utf8))
        data.append(payload)
        return data
    }

    static func _00221_atom(id: UInt32, _ payload: Data) -> Data {
        var data = Data()
        _00230_append(&data, UInt32(8 + payload.count))
        _00230_append(&data, id)
        data.append(payload)
        return data
    }

    static func _00222_key_name(_ key: String) -> Data {
        _00220_atom("keyd", Data("mdta".utf8) + Data(key.utf8))
    }

    static func _00223_well_known(_ type: UInt32) -> Data {
        var data = Data()
        _00230_append(&data, UInt32(0))
        _00230_append(&data, type)
        return data
    }

    static func _00224_named_type(_ name: String) -> Data {
        var data = Data()
        _00230_append(&data, UInt32(1))
        data.append(Data(name.utf8))
        return data
    }

    static func _00225_format(keys: Data) throws -> CMFormatDescription {
        var body = Data(count: 6)
        _00232_append(&body, UInt16(1))
        body.append(_00220_atom("keys", keys))
        let description = _00220_atom("mebx", body)
        var out: CMFormatDescription?
        let status = description.withUnsafeBytes { raw -> OSStatus in
            CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionData(
                allocator: kCFAllocatorDefault,
                bigEndianMetadataDescriptionData: raw.bindMemory(to: UInt8.self).baseAddress!,
                size: description.count,
                flavor: nil,
                formatDescriptionOut: &out
            )
        }
        guard status == noErr, let out else { throw maker_error("could not describe the Live Photo metadata (\(status))") }
        return out
    }

    static func _00226_sample(_ bytes: Data, format: CMFormatDescription, at time: CMTime, lasting duration: CMTime) throws -> CMSampleBuffer {
        var block: CMBlockBuffer?
        var status = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes.count,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
            dataLength: bytes.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
        )
        guard status == noErr, let block else { throw maker_error("could not make a metadata sample (\(status))") }
        status = bytes.withUnsafeBytes { raw -> OSStatus in
            CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes.count)
        }
        guard status == noErr else { throw maker_error("could not fill a metadata sample (\(status))") }
        var timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var size = bytes.count
        var out: CMSampleBuffer?
        status = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
            sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &out
        )
        guard status == noErr, let out else { throw maker_error("could not make a metadata sample (\(status))") }
        return out
    }

    static func _00230_append(_ data: inout Data, _ value: UInt32) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    static func _00231_append(_ data: inout Data, _ value: Double) {
        withUnsafeBytes(of: value.bitPattern.bigEndian) { data.append(contentsOf: $0) }
    }

    static func _00232_append(_ data: inout Data, _ value: UInt16) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    static func _00240_hex(_ text: String) -> Data {
        var bytes: [UInt8] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: 2)
            bytes.append(UInt8(text[index..<next], radix: 16)!)
            index = next
        }
        return Data(bytes)
    }

    static let camera_setup = _00240_hex(
        "62706c6973743030d301020304050c5f10214c69766550686f746f4d65746164" +
        "61746153657475704461746156657273696f6e5d53797374656d56657273696f" +
        "6e5f10114672616d65776f726b56657273696f6e731001d3060708090a0b5f10" +
        "1350726f647563744275696c6456657273696f6e5b50726f647563744e616d65" +
        "5e50726f6475637456657273696f6e583231413532373768596950686f6e6520" +
        "4f535431372e30d40d0e0f10111213145a436f72654d6f74696f6e5d434d4361" +
        "7074757265436f72655e483130495350536572766963657359436f72654d6564" +
        "696158323836382e302e32573434362e352e335432302e325e333034352e3639" +
        "2e322e31312e340008000f0033004100550057005e00740080008f009800a200" +
        "a700b000bb00c900d800e200eb00f300f8000000000000020100000000000000" +
        "1500000000000000000000000000000107")

    static let camera_info = _00240_hex(
        "03000000bdc36d3ce3b5eb6d800000007b80ad425a2d64410a08cb3e7feea6bd" +
        "79e9f63f000080400400ff000000000000000000000000000000000000000000" +
        "07000000525e873ee66e52bf1b2a6ac4d37862bf761ed23dde3f8ec313f52f39" +
        "b2f04439ff309dbf1a17f1ed1b070000206796ed1b0700000000000000000000" +
        "0000000000000000")
}
