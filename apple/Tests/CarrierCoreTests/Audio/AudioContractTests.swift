import Foundation
import Testing

@testable import CarrierCore

/// `audio-contract.json` is what the audio core says and takes, written by `src/audio/app-contract.test.ts`.
private struct Contract: Decodable {
    struct Models: Decodable { let models: [AudioModelStatus] }
    let models: Models
    let notices: [AudioNotice]
    let samples: [Float]
    let decoded: [Float]
}

private func contract() throws -> (Contract, requests: [[String: Any]]) {
    let data = try Data(contentsOf: testPaths().fixtures.appendingPathComponent("audio-contract.json"))
    let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    return (try JSONDecoder().decode(Contract.self, from: data), try #require(object["requests"] as? [[String: Any]]))
}

@Test func theAppListsTheModelsOfTheAudioCore() throws {
    let told = try contract().0.models.models
    let hearing = told.filter { $0.does == "hears" }
    #expect(AudioCatalog.hearing.map(AudioCatalog.coreID) == hearing.map(\.id))
    for (model, one) in zip(AudioCatalog.hearing, hearing) {
        #expect(model.name == one.name && model.bytes == one.bytes && model.licence == one.licence && model.card == one.card)
        #expect(model.languages == Set(one.languages) && model.detectsLanguage == one.detectsLanguage)
        #expect(model.partial == (one.partial == "chunked" ? .chunked : .atTheEnd))
    }
    #expect(AudioCatalog.callHearing.map(AudioCatalog.coreID) == hearing.filter { $0.inCalls == true }.map(\.id))
    let speaking = try #require(told.first { $0.does == "speaks" })
    #expect(speaking.id == AudioCatalog.speakingID && speaking.name == AudioCatalog.speakingName && speaking.bytes == AudioCatalog.speakingBytes)
    #expect(speaking.licence == AudioCatalog.speakingLicence && speaking.card == AudioCatalog.speakingCard)
    #expect(speaking.voices?.map { AudioCatalog.Voice(id: $0.id, name: $0.name, female: $0.female, trait: $0.trait) } == AudioCatalog.voices)
    #expect(AudioCatalog.voices.allSatisfy { callVoiceTrait($0.trait) != .other })
    #expect(told.count == hearing.count + 1)
    #expect(SpeechModelCatalog.problems(in: AudioCatalog.hearing).isEmpty)
}

@Test func whatTheCoreSaysIsRead() throws {
    var heard: [AudioHeard] = []
    for notice in try contract().0.notices {
        switch notice {
        case .models(let models):
            let refusal = Refusal(code: "audio.noSpace", text: "There is not enough space on the disk")
            #expect(models.map(\.state) == [.absent, .downloading(0.25), .failed(refusal), .ready])
        case .heard(let stream, let one):
            #expect(stream == "s")
            heard.append(one)
        case .sound(let utterance, _, let rate):
            #expect(utterance == "u" && rate == 44_100)
        }
    }
    let stopped = Refusal(code: "audio.stopped", params: ["detail": "it failed while hearing"], text: "The speech model stopped: it failed while hearing")
    #expect(heard == [.partial(firm: "one ", tentative: "two"), .final("one two"), .ended, .began, .talking("one"), .nothing, .said("one two"), .failed(stopped)])
}

@Test func theRequestsAreTheOnesTheCoreTakes() throws {
    let (contract, requests) = try contract()
    let sound = AudioSound.encode(contract.samples)
    let mine: [AudioRequest] = [
        .models, .download(model: "parakeet-ultra"), .cancelDownload(model: "parakeet-ultra"), .deleteModel(model: "parakeet-ultra"), .prepare(model: "parakeet-ultra"),
        .listen(stream: "s", model: "parakeet-ultra", language: nil, how: .dictation), .listen(stream: "s", model: "parakeet-ultra", language: "es", how: .call),
        .hear(stream: "s", sound: sound), .follow(stream: "s", on: true), .forget(stream: "s"), .finish(stream: "s"), .leave(stream: "s"),
        .speak(utterance: "u", model: "supertonic-3", voice: "f1", language: "es", text: "Hola."), .hush(utterance: "u"),
    ]
    #expect(mine.count == requests.count)
    for (request, theirs) in zip(mine, requests) {
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(request.wire.fields)) as? [String: Any])
        object["cmd"] = request.wire.cmd
        object["id"] = theirs["id"]
        #expect(object as NSDictionary == theirs as NSDictionary)
    }
    #expect(AudioSound.decode(sound) == contract.decoded)
}
