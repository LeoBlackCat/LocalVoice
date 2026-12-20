# Grammar model bake-off

Device: `saved outputs`

## Summary, raw input

| Metric | gector-roberta-base-5k [default] (cpu) | gector-roberta-base-5k [tuned] (cpu) | coedit-large (cpu) | gec-t5_small (cpu) |
|---|---|---|---|---|
| errors: exact fix | 20/26 | 18/26 | 17/26 | 23/26 |
| errors: missed | 0/26 | 1/26 | 2/26 | 0/26 |
| correct: false alarms | 1/14 | 0/14 | 2/14 | 1/14 |
| spoken ok: false alarms | 1/6 | 0/6 | 0/6 | 0/6 |
| spoken errors: exact fix | 4/5 | 3/5 | 5/5 | 4/5 |
| spoken errors: missed | 0/5 | 1/5 | 0/5 | 1/5 |
| median ms / sentence | 161 | 159 | 957 | 233 |

## Summary, filtered input

| Metric | gector-roberta-base-5k [default] (cpu) | gector-roberta-base-5k [tuned] (cpu) | coedit-large (cpu) | gec-t5_small (cpu) |
|---|---|---|---|---|
| errors: exact fix | 20/26 | 18/26 | 17/26 | 23/26 |
| errors: missed | 0/26 | 1/26 | 2/26 | 0/26 |
| correct: false alarms | 1/14 | 0/14 | 3/14 | 1/14 |
| spoken ok: false alarms | 0/6 | 0/6 | 0/6 | 0/6 |
| spoken errors: exact fix | 4/5 | 3/5 | 5/5 | 5/5 |
| spoken errors: missed | 0/5 | 1/5 | 0/5 | 0/5 |
| median ms / sentence | 161 | 159 | 882 | 214 |

## Every output

### gector-roberta-base-5k [default] (cpu)

| id | cond | input | output | edits | verdict |
|---|---|---|---|---|---|
| e01 | raw | He go to work every day. | He goes to work every day. | go -> goes | exact fix |
| e02 | raw | I have went there last year. | I went there last year. | -have | exact fix |
| e03 | raw | She don't like coffee. | She doesn't like coffee. | do -> does | exact fix |
| e04 | raw | I am agree with you. | I agree with you. | -am | exact fix |
| e05 | raw | We was very tired after the trip. | We were very tired after the trip. | was -> were | exact fix |
| e06 | raw | I bought new phone yesterday. | I bought a new phone yesterday. | +a | exact fix |
| e07 | raw | It depends from the weather. | It depends on the weather. | from -> on | exact fix |
| e08 | raw | I didn't went to the meeting. | I didn't go to the meeting. | went -> go | exact fix |
| e09 | raw | There is many people in the room. | There were many people in the room. | is -> were | other edit |
| e10 | raw | I live here since 2020. | I have lived here since 2020. | live -> have lived | exact fix |
| e11 | raw | He said me that he was busy. | He said to me that he was busy. | +to | exact fix |
| e12 | raw | I look forward to meet you. | I look forward to meeting you. | meet -> meeting | exact fix |
| e13 | raw | She is married with a doctor. | She is married to a doctor. | with -> to | exact fix |
| e14 | raw | How long you are working here? | How long will you work here? | +will; are working -> work | other edit |
| e15 | raw | I have many informations about it. | I have information about it. | many informations -> information | other edit |
| e16 | raw | If I will see him, I will tell him. | If I see him, I will tell him. | -will | exact fix |
| e17 | raw | He is engineer in big company. | He is an engineer in a big company. | +an; +a | exact fix |
| e18 | raw | I am working here for five years. | I have been working here for five years. | am -> have been | exact fix |
| e19 | raw | Yesterday I go to the gym and train legs. | Yesterday I went to the gym and trained my legs. | go -> went; train -> trained my | exact fix |
| e20 | raw | Can you explain me this rule? | Can you explain to me this rule? | +to | other edit |
| e21 | raw | I am boring at this meeting. | I was bored at this meeting. | am boring -> was bored | other edit |
| e22 | raw | The people is waiting outside. | People were waiting outside. | -the; is -> were | other edit |
| e23 | raw | I want that you help me. | I want you to help me. | -that; +to | exact fix |
| e24 | raw | She suggested me to take a taxi. | She suggested I take a taxi. | me to -> i | exact fix |
| e25 | raw | Why you didn't tell me? | Why didn't you tell me? | -you; +you | exact fix |
| e26 | raw | I very like this place. | I really like this place. | very -> really | exact fix |
| c01 | raw | I went to the gym yesterday. | I went to the gym yesterday. | none | ok (silent) |
| c02 | raw | She doesn't like coffee, but she drinks tea. | She doesn't like coffee, but she drinks tea. | none | ok (silent) |
| c03 | raw | We've been working on this for two years. | We've been working on this for two years. | none | ok (silent) |
| c04 | raw | Could you send me the file when you get a chance? | Could you send me the file when you get a chance? | none | ok (silent) |
| c05 | raw | I'm not sure that's going to work. | I'm not sure that's going to work. | none | ok (silent) |
| c06 | raw | If I see him, I'll tell him. | If I see him, I'll tell him. | none | ok (silent) |
| c07 | raw | There are a lot of people outside. | There were a lot of people outside. | are -> were | FALSE ALARM |
| c08 | raw | He told me he was busy. | He told me he was busy. | none | ok (silent) |
| c09 | raw | I'm gonna grab a coffee, do you want one? | I'm gonna grab a coffee. Do you want one? | none | ok (silent) |
| c10 | raw | Yeah, that makes sense. | Yeah, that makes sense. | none | ok (silent) |
| c11 | raw | Honestly, I have no idea where he is. | Honestly, I have no idea where he is. | none | ok (silent) |
| c12 | raw | Let me think about it and get back to you. | Let me think about it and get back to you. | none | ok (silent) |
| c13 | raw | The data is stored locally on the device. | The data is stored locally on the device. | none | ok (silent) |
| c14 | raw | Who did you talk to yesterday? | Who did you talk to yesterday? | none | ok (silent) |
| s01 | raw | So, um, I think we should, uh, start with the first part. | So, um, I think we should, uh, start with the first part. | none | ok (silent) |
| s02 | raw | I I went to the the office this morning. | went to the office this morning. | -i | FALSE ALARM |
| s03 | raw | Well, you know, it's kind of hard to explain. | Well, you know, it's kind of hard to explain. | none | ok (silent) |
| s04 | raw | We could, I mean, we could try it tomorrow. | We could, I mean, we could try it tomorrow. | none | ok (silent) |
| s05 | raw | Uh, yeah, I was, like, really tired after the flight. | Uh, yeah, I was, like, really tired after the flight. | none | ok (silent) |
| s06 | raw | It's, uh, it's not really what I expected. | It's, uh, it's not really what I expected. | none | ok (silent) |
| x01 | raw | Um, yesterday I go to, uh, to the market. | Um, yesterday I went to, uh, to the market. | go -> went | exact fix |
| x02 | raw | He, uh, he don't know about it. | He, uh, he didn't know about it. | do -> did | other edit |
| x03 | raw | So I, I have went there, like, two times. | So I I have gone there, like, two times. | went -> gone | exact fix |
| x04 | raw | We was, um, waiting for you. | We were, um, waiting for you. | was -> were | exact fix |
| x05 | raw | I'm, uh, agree with this plan. | I, uh, agree with this plan. | -am | exact fix |
| o01 | raw | My English little-little. | My English is small. | little little -> is small | (open) |
| o02 | raw | Me and him was going to shop. | Me and he were going to a shop. | him was -> he were; +a | (open) |
| o03 | raw | This app very good for learn English. | This app is very good for learning English. | +is; learn -> learning | (open) |
| o04 | raw | Yesterday was raining whole day and we no go nowhere. | Yesterday it rained the whole day and we didn't go anywhere. | was raining -> it rained the; no -> did not; nowhere -> anywhere | (open) |
| e01 | filtered | He go to work every day. | He goes to work every day. | go -> goes | exact fix |
| e02 | filtered | I have went there last year. | I went there last year. | -have | exact fix |
| e03 | filtered | She don't like coffee. | She doesn't like coffee. | do -> does | exact fix |
| e04 | filtered | I am agree with you. | I agree with you. | -am | exact fix |
| e05 | filtered | We was very tired after the trip. | We were very tired after the trip. | was -> were | exact fix |
| e06 | filtered | I bought new phone yesterday. | I bought a new phone yesterday. | +a | exact fix |
| e07 | filtered | It depends from the weather. | It depends on the weather. | from -> on | exact fix |
| e08 | filtered | I didn't went to the meeting. | I didn't go to the meeting. | went -> go | exact fix |
| e09 | filtered | There is many people in the room. | There were many people in the room. | is -> were | other edit |
| e10 | filtered | I live here since 2020. | I have lived here since 2020. | live -> have lived | exact fix |
| e11 | filtered | He said me that he was busy. | He said to me that he was busy. | +to | exact fix |
| e12 | filtered | I look forward to meet you. | I look forward to meeting you. | meet -> meeting | exact fix |
| e13 | filtered | She is married with a doctor. | She is married to a doctor. | with -> to | exact fix |
| e14 | filtered | How long you are working here? | How long will you work here? | +will; are working -> work | other edit |
| e15 | filtered | I have many informations about it. | I have information about it. | many informations -> information | other edit |
| e16 | filtered | If I will see him, I will tell him. | If I see him, I will tell him. | -will | exact fix |
| e17 | filtered | He is engineer in big company. | He is an engineer in a big company. | +an; +a | exact fix |
| e18 | filtered | I am working here for five years. | I have been working here for five years. | am -> have been | exact fix |
| e19 | filtered | Yesterday I go to the gym and train legs. | Yesterday I went to the gym and trained my legs. | go -> went; train -> trained my | exact fix |
| e20 | filtered | Can you explain me this rule? | Can you explain to me this rule? | +to | other edit |
| e21 | filtered | I am boring at this meeting. | I was bored at this meeting. | am boring -> was bored | other edit |
| e22 | filtered | The people is waiting outside. | People were waiting outside. | -the; is -> were | other edit |
| e23 | filtered | I want that you help me. | I want you to help me. | -that; +to | exact fix |
| e24 | filtered | She suggested me to take a taxi. | She suggested I take a taxi. | me to -> i | exact fix |
| e25 | filtered | Why you didn't tell me? | Why didn't you tell me? | -you; +you | exact fix |
| e26 | filtered | I very like this place. | I really like this place. | very -> really | exact fix |
| c01 | filtered | I went to the gym yesterday. | I went to the gym yesterday. | none | ok (silent) |
| c02 | filtered | She doesn't like coffee, but she drinks tea. | She doesn't like coffee, but she drinks tea. | none | ok (silent) |
| c03 | filtered | We've been working on this for two years. | We've been working on this for two years. | none | ok (silent) |
| c04 | filtered | Could you send me the file when you get a chance? | Could you send me the file when you get a chance? | none | ok (silent) |
| c05 | filtered | I'm not sure that's going to work. | I'm not sure that's going to work. | none | ok (silent) |
| c06 | filtered | If I see him, I'll tell him. | If I see him, I'll tell him. | none | ok (silent) |
| c07 | filtered | There are a lot of people outside. | There were a lot of people outside. | are -> were | FALSE ALARM |
| c08 | filtered | He told me he was busy. | He told me he was busy. | none | ok (silent) |
| c09 | filtered | I'm gonna grab a coffee, do you want one? | I'm gonna grab a coffee. Do you want one? | none | ok (silent) |
| c10 | filtered | That makes sense. | That makes sense. | none | ok (silent) |
| c11 | filtered | Honestly, I have no idea where he is. | Honestly, I have no idea where he is. | none | ok (silent) |
| c12 | filtered | Let me think about it and get back to you. | Let me think about it and get back to you. | none | ok (silent) |
| c13 | filtered | The data is stored locally on the device. | The data is stored locally on the device. | none | ok (silent) |
| c14 | filtered | Who did you talk to yesterday? | Who did you talk to yesterday? | none | ok (silent) |
| s01 | filtered | So I think we should start with the first part. | So I think we should start with the first part. | none | ok (silent) |
| s02 | filtered | I went to the office this morning. | I went to the office this morning. | none | ok (silent) |
| s03 | filtered | Well it's kind of hard to explain. | Well, it's kind of hard to explain. | none | ok (silent) |
| s04 | filtered | We could try it tomorrow. | We could try it tomorrow. | none | ok (silent) |
| s05 | filtered | I was really tired after the flight. | I was really tired after the flight. | none | ok (silent) |
| s06 | filtered | It's not really what I expected. | It's not really what I expected. | none | ok (silent) |
| x01 | filtered | Yesterday I go to the market. | Yesterday I went to the market. | go -> went | exact fix |
| x02 | filtered | He don't know about it. | He didn't know about it. | do -> did | other edit |
| x03 | filtered | So I have went there two times. | So I have gone there two times. | went -> gone | exact fix |
| x04 | filtered | We was waiting for you. | We were waiting for you. | was -> were | exact fix |
| x05 | filtered | I'm agree with this plan. | I agree with this plan. | -am | exact fix |
| o01 | filtered | My English little-little. | My English is small. | little little -> is small | (open) |
| o02 | filtered | Me and him was going to shop. | Me and he were going to a shop. | him was -> he were; +a | (open) |
| o03 | filtered | This app very good for learn English. | This app is very good for learning English. | +is; learn -> learning | (open) |
| o04 | filtered | Yesterday was raining whole day and we no go nowhere. | Yesterday it rained the whole day and we didn't go anywhere. | was raining -> it rained the; no -> did not; nowhere -> anywhere | (open) |

### gector-roberta-base-5k [tuned] (cpu)

| id | cond | input | output | edits | verdict |
|---|---|---|---|---|---|
| e01 | raw | He go to work every day. | He goes to work every day. | go -> goes | exact fix |
| e02 | raw | I have went there last year. | I went there last year. | -have | exact fix |
| e03 | raw | She don't like coffee. | She doesn't like coffee. | do -> does | exact fix |
| e04 | raw | I am agree with you. | I agree with you. | -am | exact fix |
| e05 | raw | We was very tired after the trip. | We were very tired after the trip. | was -> were | exact fix |
| e06 | raw | I bought new phone yesterday. | I bought a new phone yesterday. | +a | exact fix |
| e07 | raw | It depends from the weather. | It depends on the weather. | from -> on | exact fix |
| e08 | raw | I didn't went to the meeting. | I didn't go to the meeting. | went -> go | exact fix |
| e09 | raw | There is many people in the room. | There were many people in the room. | is -> were | other edit |
| e10 | raw | I live here since 2020. | I have lived here since 2020. | live -> have lived | exact fix |
| e11 | raw | He said me that he was busy. | He said to me that he was busy. | +to | exact fix |
| e12 | raw | I look forward to meet you. | I look forward to meeting you. | meet -> meeting | exact fix |
| e13 | raw | She is married with a doctor. | She is married to a doctor. | with -> to | exact fix |
| e14 | raw | How long you are working here? | How long have you working here? | +have; -are | other edit |
| e15 | raw | I have many informations about it. | I have a information about it. | many informations -> a information | other edit |
| e16 | raw | If I will see him, I will tell him. | If I see him, I will tell him. | -will | exact fix |
| e17 | raw | He is engineer in big company. | He is an engineer in a big company. | +an; +a | exact fix |
| e18 | raw | I am working here for five years. | I have been working here for five years. | am -> have been | exact fix |
| e19 | raw | Yesterday I go to the gym and train legs. | Yesterday I went to the gym and train legs. | go -> went | other edit |
| e20 | raw | Can you explain me this rule? | Can you explain to me this rule? | +to | other edit |
| e21 | raw | I am boring at this meeting. | I was bored at this meeting. | am boring -> was bored | other edit |
| e22 | raw | The people is waiting outside. | The people were waiting outside. | is -> were | other edit |
| e23 | raw | I want that you help me. | I want you to help me. | -that; +to | exact fix |
| e24 | raw | She suggested me to take a taxi. | She suggested me to take a taxi. | none | MISSED |
| e25 | raw | Why you didn't tell me? | Why didn't you tell me? | -you; +you | exact fix |
| e26 | raw | I very like this place. | I really like this place. | very -> really | exact fix |
| c01 | raw | I went to the gym yesterday. | I went to the gym yesterday. | none | ok (silent) |
| c02 | raw | She doesn't like coffee, but she drinks tea. | She doesn't like coffee, but she drinks tea. | none | ok (silent) |
| c03 | raw | We've been working on this for two years. | We've been working on this for two years. | none | ok (silent) |
| c04 | raw | Could you send me the file when you get a chance? | Could you send me the file when you get a chance? | none | ok (silent) |
| c05 | raw | I'm not sure that's going to work. | I'm not sure that's going to work. | none | ok (silent) |
| c06 | raw | If I see him, I'll tell him. | If I see him, I'll tell him. | none | ok (silent) |
| c07 | raw | There are a lot of people outside. | There are a lot of people outside. | none | ok (silent) |
| c08 | raw | He told me he was busy. | He told me he was busy. | none | ok (silent) |
| c09 | raw | I'm gonna grab a coffee, do you want one? | I'm gonna grab a coffee. Do you want one? | none | ok (silent) |
| c10 | raw | Yeah, that makes sense. | Yeah, that makes sense. | none | ok (silent) |
| c11 | raw | Honestly, I have no idea where he is. | Honestly, I have no idea where he is. | none | ok (silent) |
| c12 | raw | Let me think about it and get back to you. | Let me think about it and get back to you. | none | ok (silent) |
| c13 | raw | The data is stored locally on the device. | The data is stored locally on the device. | none | ok (silent) |
| c14 | raw | Who did you talk to yesterday? | Who did you talk to yesterday? | none | ok (silent) |
| s01 | raw | So, um, I think we should, uh, start with the first part. | So, um, I think we should, uh, start with the first part. | none | ok (silent) |
| s02 | raw | I I went to the the office this morning. | I I went to the office this morning. | none | ok (silent) |
| s03 | raw | Well, you know, it's kind of hard to explain. | Well, you know, it's kind of hard to explain. | none | ok (silent) |
| s04 | raw | We could, I mean, we could try it tomorrow. | We could, I mean, we could try it tomorrow. | none | ok (silent) |
| s05 | raw | Uh, yeah, I was, like, really tired after the flight. | Uh, yeah, I was, like, really tired after the flight. | none | ok (silent) |
| s06 | raw | It's, uh, it's not really what I expected. | It's, uh, it's not really what I expected. | none | ok (silent) |
| x01 | raw | Um, yesterday I go to, uh, to the market. | Um, yesterday I went to, uh, to the market. | go -> went | exact fix |
| x02 | raw | He, uh, he don't know about it. | He, uh, he didn't know about it. | do -> did | other edit |
| x03 | raw | So I, I have went there, like, two times. | So I, I have went there, like, two times. | none | MISSED |
| x04 | raw | We was, um, waiting for you. | We were, um, waiting for you. | was -> were | exact fix |
| x05 | raw | I'm, uh, agree with this plan. | I, uh, agree with this plan. | -am | exact fix |
| o01 | raw | My English little-little. | My English is small. | little little -> is small | (open) |
| o02 | raw | Me and him was going to shop. | Me and him were going to shop. | was -> were | (open) |
| o03 | raw | This app very good for learn English. | This app is very good for learning English. | +is; learn -> learning | (open) |
| o04 | raw | Yesterday was raining whole day and we no go nowhere. | Yesterday it rained the whole day and we no go nowhere. | was raining -> it rained the | (open) |
| e01 | filtered | He go to work every day. | He goes to work every day. | go -> goes | exact fix |
| e02 | filtered | I have went there last year. | I went there last year. | -have | exact fix |
| e03 | filtered | She don't like coffee. | She doesn't like coffee. | do -> does | exact fix |
| e04 | filtered | I am agree with you. | I agree with you. | -am | exact fix |
| e05 | filtered | We was very tired after the trip. | We were very tired after the trip. | was -> were | exact fix |
| e06 | filtered | I bought new phone yesterday. | I bought a new phone yesterday. | +a | exact fix |
| e07 | filtered | It depends from the weather. | It depends on the weather. | from -> on | exact fix |
| e08 | filtered | I didn't went to the meeting. | I didn't go to the meeting. | went -> go | exact fix |
| e09 | filtered | There is many people in the room. | There were many people in the room. | is -> were | other edit |
| e10 | filtered | I live here since 2020. | I have lived here since 2020. | live -> have lived | exact fix |
| e11 | filtered | He said me that he was busy. | He said to me that he was busy. | +to | exact fix |
| e12 | filtered | I look forward to meet you. | I look forward to meeting you. | meet -> meeting | exact fix |
| e13 | filtered | She is married with a doctor. | She is married to a doctor. | with -> to | exact fix |
| e14 | filtered | How long you are working here? | How long have you working here? | +have; -are | other edit |
| e15 | filtered | I have many informations about it. | I have a information about it. | many informations -> a information | other edit |
| e16 | filtered | If I will see him, I will tell him. | If I see him, I will tell him. | -will | exact fix |
| e17 | filtered | He is engineer in big company. | He is an engineer in a big company. | +an; +a | exact fix |
| e18 | filtered | I am working here for five years. | I have been working here for five years. | am -> have been | exact fix |
| e19 | filtered | Yesterday I go to the gym and train legs. | Yesterday I went to the gym and train legs. | go -> went | other edit |
| e20 | filtered | Can you explain me this rule? | Can you explain to me this rule? | +to | other edit |
| e21 | filtered | I am boring at this meeting. | I was bored at this meeting. | am boring -> was bored | other edit |
| e22 | filtered | The people is waiting outside. | The people were waiting outside. | is -> were | other edit |
| e23 | filtered | I want that you help me. | I want you to help me. | -that; +to | exact fix |
| e24 | filtered | She suggested me to take a taxi. | She suggested me to take a taxi. | none | MISSED |
| e25 | filtered | Why you didn't tell me? | Why didn't you tell me? | -you; +you | exact fix |
| e26 | filtered | I very like this place. | I really like this place. | very -> really | exact fix |
| c01 | filtered | I went to the gym yesterday. | I went to the gym yesterday. | none | ok (silent) |
| c02 | filtered | She doesn't like coffee, but she drinks tea. | She doesn't like coffee, but she drinks tea. | none | ok (silent) |
| c03 | filtered | We've been working on this for two years. | We've been working on this for two years. | none | ok (silent) |
| c04 | filtered | Could you send me the file when you get a chance? | Could you send me the file when you get a chance? | none | ok (silent) |
| c05 | filtered | I'm not sure that's going to work. | I'm not sure that's going to work. | none | ok (silent) |
| c06 | filtered | If I see him, I'll tell him. | If I see him, I'll tell him. | none | ok (silent) |
| c07 | filtered | There are a lot of people outside. | There are a lot of people outside. | none | ok (silent) |
| c08 | filtered | He told me he was busy. | He told me he was busy. | none | ok (silent) |
| c09 | filtered | I'm gonna grab a coffee, do you want one? | I'm gonna grab a coffee. Do you want one? | none | ok (silent) |
| c10 | filtered | That makes sense. | That makes sense. | none | ok (silent) |
| c11 | filtered | Honestly, I have no idea where he is. | Honestly, I have no idea where he is. | none | ok (silent) |
| c12 | filtered | Let me think about it and get back to you. | Let me think about it and get back to you. | none | ok (silent) |
| c13 | filtered | The data is stored locally on the device. | The data is stored locally on the device. | none | ok (silent) |
| c14 | filtered | Who did you talk to yesterday? | Who did you talk to yesterday? | none | ok (silent) |
| s01 | filtered | So I think we should start with the first part. | So I think we should start with the first part. | none | ok (silent) |
| s02 | filtered | I went to the office this morning. | I went to the office this morning. | none | ok (silent) |
| s03 | filtered | Well it's kind of hard to explain. | Well, it's kind of hard to explain. | none | ok (silent) |
| s04 | filtered | We could try it tomorrow. | We could try it tomorrow. | none | ok (silent) |
| s05 | filtered | I was really tired after the flight. | I was really tired after the flight. | none | ok (silent) |
| s06 | filtered | It's not really what I expected. | It's not really what I expected. | none | ok (silent) |
| x01 | filtered | Yesterday I go to the market. | Yesterday I went to the market. | go -> went | exact fix |
| x02 | filtered | He don't know about it. | He didn't know about it. | do -> did | other edit |
| x03 | filtered | So I have went there two times. | So I have went there two times. | none | MISSED |
| x04 | filtered | We was waiting for you. | We were waiting for you. | was -> were | exact fix |
| x05 | filtered | I'm agree with this plan. | I agree with this plan. | -am | exact fix |
| o01 | filtered | My English little-little. | My English is small. | little little -> is small | (open) |
| o02 | filtered | Me and him was going to shop. | Me and him were going to shop. | was -> were | (open) |
| o03 | filtered | This app very good for learn English. | This app is very good for learning English. | +is; learn -> learning | (open) |
| o04 | filtered | Yesterday was raining whole day and we no go nowhere. | Yesterday it rained the whole day and we no go nowhere. | was raining -> it rained the | (open) |

### coedit-large (cpu)

| id | cond | input | output | edits | verdict |
|---|---|---|---|---|---|
| e01 | raw | He go to work every day. | He goes to work every day. | go -> goes | exact fix |
| e02 | raw | I have went there last year. | I went there last year. | -have | exact fix |
| e03 | raw | She don't like coffee. | She doesn't like coffee. | do -> does | exact fix |
| e04 | raw | I am agree with you. | I agree with you. | -am | exact fix |
| e05 | raw | We was very tired after the trip. | We were very tired after the trip. | was -> were | exact fix |
| e06 | raw | I bought new phone yesterday. | I bought a new phone yesterday. | +a | exact fix |
| e07 | raw | It depends from the weather. | It depends on the weather. | from -> on | exact fix |
| e08 | raw | I didn't went to the meeting. | I didn't didn't go to the meeting. | went -> did not go | other edit |
| e09 | raw | There is many people in the room. | There are many people in the room. | is -> are | exact fix |
| e10 | raw | I live here since 2020. | I have lived here since 2020. | live -> have lived | exact fix |
| e11 | raw | He said me that he was busy. | He said to me that he was busy. | +to | exact fix |
| e12 | raw | I look forward to meet you. | I look forward to meeting you. | meet -> meeting | exact fix |
| e13 | raw | She is married with a doctor. | She is married to a doctor. | with -> to | exact fix |
| e14 | raw | How long you are working here? | How long will you be working here? | +will; are -> be | other edit |
| e15 | raw | I have many informations about it. | I have many information about it. | informations -> information | other edit |
| e16 | raw | If I will see him, I will tell him. | If I will see him, I will tell him. | none | MISSED |
| e17 | raw | He is engineer in big company. | He is an engineer in a big company. | +an; +a | exact fix |
| e18 | raw | I am working here for five years. | I have been working here for five years. | am -> have been | exact fix |
| e19 | raw | Yesterday I go to the gym and train legs. | Yesterday I went to the gym and trained my legs. | go -> went; train -> trained my | exact fix |
| e20 | raw | Can you explain me this rule? | Can you explain to me this rule? | +to | other edit |
| e21 | raw | I am boring at this meeting. | I am boring at this meeting. | none | MISSED |
| e22 | raw | The people is waiting outside. | The people are waiting outside. | is -> are | exact fix |
| e23 | raw | I want that you help me. | I want that you can help me. | +can | other edit |
| e24 | raw | She suggested me to take a taxi. | She suggested to me to take a taxi. | +to | other edit |
| e25 | raw | Why you didn't tell me? | Why didn't you tell me? | -you; +you | exact fix |
| e26 | raw | I very like this place. | I very much like this place. | +much | other edit |
| c01 | raw | I went to the gym yesterday. | Yesterday, I went to the gym. | +yesterday; -yesterday | FALSE ALARM |
| c02 | raw | She doesn't like coffee, but she drinks tea. | She doesn't like coffee, but she drinks tea. | none | ok (silent) |
| c03 | raw | We've been working on this for two years. | We've been working on this for two years. | none | ok (silent) |
| c04 | raw | Could you send me the file when you get a chance? | Could you send me the file when you get a chance? | none | ok (silent) |
| c05 | raw | I'm not sure that's going to work. | I'm not sure that it's going to work. | that's -> that it's | FALSE ALARM |
| c06 | raw | If I see him, I'll tell him. | If I see him, I'll tell him. | none | ok (silent) |
| c07 | raw | There are a lot of people outside. | There are a lot of people outside. | none | ok (silent) |
| c08 | raw | He told me he was busy. | He told me he was busy. | none | ok (silent) |
| c09 | raw | I'm gonna grab a coffee, do you want one? | I'm gonna grab a coffee. Do you want one? | none | ok (silent) |
| c10 | raw | Yeah, that makes sense. | Yeah, that makes sense. | none | ok (silent) |
| c11 | raw | Honestly, I have no idea where he is. | Honestly, I have no idea where he is. | none | ok (silent) |
| c12 | raw | Let me think about it and get back to you. | Let me think about it and get back to you. | none | ok (silent) |
| c13 | raw | The data is stored locally on the device. | The data is stored locally on the device. | none | ok (silent) |
| c14 | raw | Who did you talk to yesterday? | Who did you talk to yesterday? | none | ok (silent) |
| s01 | raw | So, um, I think we should, uh, start with the first part. | So, um, I think we should, uh, start with the first part. | none | ok (silent) |
| s02 | raw | I I went to the the office this morning. | I I went to the office this morning. | none | ok (silent) |
| s03 | raw | Well, you know, it's kind of hard to explain. | Well, you know, it's kind of hard to explain. | none | ok (silent) |
| s04 | raw | We could, I mean, we could try it tomorrow. | We could, I mean, we could try it tomorrow. | none | ok (silent) |
| s05 | raw | Uh, yeah, I was, like, really tired after the flight. | Uh, yeah, I was, like, really tired after the flight. | none | ok (silent) |
| s06 | raw | It's, uh, it's not really what I expected. | It's, uh, it's not really what I expected. | none | ok (silent) |
| x01 | raw | Um, yesterday I go to, uh, to the market. | Um, yesterday I went to, uh, to the market. | go -> went | exact fix |
| x02 | raw | He, uh, he don't know about it. | He, uh, he doesn't know about it. | do -> does | exact fix |
| x03 | raw | So I, I have went there, like, two times. | So I have gone there, like, two times. | went -> gone | exact fix |
| x04 | raw | We was, um, waiting for you. | We were, um, waiting for you. | was -> were | exact fix |
| x05 | raw | I'm, uh, agree with this plan. | I, uh, agree with this plan. | -am | exact fix |
| o01 | raw | My English little-little. | My English is little-little. | +is | (open) |
| o02 | raw | Me and him was going to shop. | Me and him were going to the shop. | was -> were; +the | (open) |
| o03 | raw | This app very good for learn English. | This app is very good for learning English. | +is; learn -> learning | (open) |
| o04 | raw | Yesterday was raining whole day and we no go nowhere. | Yesterday it was raining the whole day, and we could not go anywhere. | +it; +the; no -> could not; nowhere -> anywhere | (open) |
| e01 | filtered | He go to work every day. | He goes to work every day. | go -> goes | exact fix |
| e02 | filtered | I have went there last year. | I went there last year. | -have | exact fix |
| e03 | filtered | She don't like coffee. | She doesn't like coffee. | do -> does | exact fix |
| e04 | filtered | I am agree with you. | I agree with you. | -am | exact fix |
| e05 | filtered | We was very tired after the trip. | We were very tired after the trip. | was -> were | exact fix |
| e06 | filtered | I bought new phone yesterday. | I bought a new phone yesterday. | +a | exact fix |
| e07 | filtered | It depends from the weather. | It depends on the weather. | from -> on | exact fix |
| e08 | filtered | I didn't went to the meeting. | I didn't didn't go to the meeting. | went -> did not go | other edit |
| e09 | filtered | There is many people in the room. | There are many people in the room. | is -> are | exact fix |
| e10 | filtered | I live here since 2020. | I have lived here since 2020. | live -> have lived | exact fix |
| e11 | filtered | He said me that he was busy. | He said to me that he was busy. | +to | exact fix |
| e12 | filtered | I look forward to meet you. | I look forward to meeting you. | meet -> meeting | exact fix |
| e13 | filtered | She is married with a doctor. | She is married to a doctor. | with -> to | exact fix |
| e14 | filtered | How long you are working here? | How long will you be working here? | +will; are -> be | other edit |
| e15 | filtered | I have many informations about it. | I have many information about it. | informations -> information | other edit |
| e16 | filtered | If I will see him, I will tell him. | If I will see him, I will tell him. | none | MISSED |
| e17 | filtered | He is engineer in big company. | He is an engineer in a big company. | +an; +a | exact fix |
| e18 | filtered | I am working here for five years. | I have been working here for five years. | am -> have been | exact fix |
| e19 | filtered | Yesterday I go to the gym and train legs. | Yesterday I went to the gym and trained my legs. | go -> went; train -> trained my | exact fix |
| e20 | filtered | Can you explain me this rule? | Can you explain to me this rule? | +to | other edit |
| e21 | filtered | I am boring at this meeting. | I am boring at this meeting. | none | MISSED |
| e22 | filtered | The people is waiting outside. | The people are waiting outside. | is -> are | exact fix |
| e23 | filtered | I want that you help me. | I want that you can help me. | +can | other edit |
| e24 | filtered | She suggested me to take a taxi. | She suggested to me to take a taxi. | +to | other edit |
| e25 | filtered | Why you didn't tell me? | Why didn't you tell me? | -you; +you | exact fix |
| e26 | filtered | I very like this place. | I very much like this place. | +much | other edit |
| c01 | filtered | I went to the gym yesterday. | Yesterday, I went to the gym. | +yesterday; -yesterday | FALSE ALARM |
| c02 | filtered | She doesn't like coffee, but she drinks tea. | She doesn't like coffee, but she drinks tea. | none | ok (silent) |
| c03 | filtered | We've been working on this for two years. | We've been working on this for two years. | none | ok (silent) |
| c04 | filtered | Could you send me the file when you get a chance? | Could you send me the file when you get a chance? | none | ok (silent) |
| c05 | filtered | I'm not sure that's going to work. | I'm not sure that it's going to work. | that's -> that it's | FALSE ALARM |
| c06 | filtered | If I see him, I'll tell him. | If I see him, I'll tell him. | none | ok (silent) |
| c07 | filtered | There are a lot of people outside. | There are a lot of people outside. | none | ok (silent) |
| c08 | filtered | He told me he was busy. | He told me he was busy. | none | ok (silent) |
| c09 | filtered | I'm gonna grab a coffee, do you want one? | I'm gonna grab a coffee. Do you want one? | none | ok (silent) |
| c10 | filtered | That makes sense. | That makes sense to me. | +to me | FALSE ALARM |
| c11 | filtered | Honestly, I have no idea where he is. | Honestly, I have no idea where he is. | none | ok (silent) |
| c12 | filtered | Let me think about it and get back to you. | Let me think about it and get back to you. | none | ok (silent) |
| c13 | filtered | The data is stored locally on the device. | The data is stored locally on the device. | none | ok (silent) |
| c14 | filtered | Who did you talk to yesterday? | Who did you talk to yesterday? | none | ok (silent) |
| s01 | filtered | So I think we should start with the first part. | So I think we should start with the first part. | none | ok (silent) |
| s02 | filtered | I went to the office this morning. | I went to the office this morning. | none | ok (silent) |
| s03 | filtered | Well it's kind of hard to explain. | Well, it's kind of hard to explain. | none | ok (silent) |
| s04 | filtered | We could try it tomorrow. | We could try it tomorrow. | none | ok (silent) |
| s05 | filtered | I was really tired after the flight. | I was really tired after the flight. | none | ok (silent) |
| s06 | filtered | It's not really what I expected. | It's not really what I expected. | none | ok (silent) |
| x01 | filtered | Yesterday I go to the market. | Yesterday I went to the market. | go -> went | exact fix |
| x02 | filtered | He don't know about it. | He doesn't know about it. | do -> does | exact fix |
| x03 | filtered | So I have went there two times. | So I have gone there two times. | went -> gone | exact fix |
| x04 | filtered | We was waiting for you. | We were waiting for you. | was -> were | exact fix |
| x05 | filtered | I'm agree with this plan. | I agree with this plan. | -am | exact fix |
| o01 | filtered | My English little-little. | My English is little-little. | +is | (open) |
| o02 | filtered | Me and him was going to shop. | Me and him were going to the shop. | was -> were; +the | (open) |
| o03 | filtered | This app very good for learn English. | This app is very good for learning English. | +is; learn -> learning | (open) |
| o04 | filtered | Yesterday was raining whole day and we no go nowhere. | Yesterday it was raining the whole day, and we could not go anywhere. | +it; +the; no -> could not; nowhere -> anywhere | (open) |

### gec-t5_small (cpu)

| id | cond | input | output | edits | verdict |
|---|---|---|---|---|---|
| e01 | raw | He go to work every day. | He goes to work every day. | go -> goes | exact fix |
| e02 | raw | I have went there last year. | I went there last year. | -have | exact fix |
| e03 | raw | She don't like coffee. | She doesn't like coffee. | do -> does | exact fix |
| e04 | raw | I am agree with you. | I agree with you. | -am | exact fix |
| e05 | raw | We was very tired after the trip. | We were very tired after the trip. | was -> were | exact fix |
| e06 | raw | I bought new phone yesterday. | I bought a new phone yesterday. | +a | exact fix |
| e07 | raw | It depends from the weather. | It depends on the weather. | from -> on | exact fix |
| e08 | raw | I didn't went to the meeting. | I didn't go to the meeting. | went -> go | exact fix |
| e09 | raw | There is many people in the room. | There were many people in the room. | is -> were | other edit |
| e10 | raw | I live here since 2020. | I have lived here since 2020. | live -> have lived | exact fix |
| e11 | raw | He said me that he was busy. | He said to me that he was busy. | +to | exact fix |
| e12 | raw | I look forward to meet you. | I look forward to meeting you. | meet -> meeting | exact fix |
| e13 | raw | She is married with a doctor. | She is married to a doctor. | with -> to | exact fix |
| e14 | raw | How long you are working here? | How long are you working here? | +are; -are | exact fix |
| e15 | raw | I have many informations about it. | I have a lot of information about it. | many informations -> a lot of information | exact fix |
| e16 | raw | If I will see him, I will tell him. | If I see him, I will tell him. | -will | exact fix |
| e17 | raw | He is engineer in big company. | He is an engineer in a big company. | +an; +a | exact fix |
| e18 | raw | I am working here for five years. | I have been working here for five years. | am -> have been | exact fix |
| e19 | raw | Yesterday I go to the gym and train legs. | Yesterday, I went to the gym and train my legs. | go -> went; +my | other edit |
| e20 | raw | Can you explain me this rule? | Can you explain to me this rule? | +to | other edit |
| e21 | raw | I am boring at this meeting. | I am bored at this meeting. | boring -> bored | exact fix |
| e22 | raw | The people is waiting outside. | The people are waiting outside. | is -> are | exact fix |
| e23 | raw | I want that you help me. | I want you to help me. | -that; +to | exact fix |
| e24 | raw | She suggested me to take a taxi. | She suggested I take a taxi. | me to -> i | exact fix |
| e25 | raw | Why you didn't tell me? | Why didn't you tell me? | -you; +you | exact fix |
| e26 | raw | I very like this place. | I really like this place. | very -> really | exact fix |
| c01 | raw | I went to the gym yesterday. | I went to the gym yesterday. | none | ok (silent) |
| c02 | raw | She doesn't like coffee, but she drinks tea. | She doesn't like coffee, but she drinks tea. | none | ok (silent) |
| c03 | raw | We've been working on this for two years. | We've been working on this for two years. | none | ok (silent) |
| c04 | raw | Could you send me the file when you get a chance? | Could you send me the file when you get a chance? | none | ok (silent) |
| c05 | raw | I'm not sure that's going to work. | I'm not sure that's going to work. | none | ok (silent) |
| c06 | raw | If I see him, I'll tell him. | If I see him, I'll tell him. | none | ok (silent) |
| c07 | raw | There are a lot of people outside. | There were a lot of people outside. | are -> were | FALSE ALARM |
| c08 | raw | He told me he was busy. | He told me he was busy. | none | ok (silent) |
| c09 | raw | I'm gonna grab a coffee, do you want one? | I'm gonna grab a coffee. Do you want one? | none | ok (silent) |
| c10 | raw | Yeah, that makes sense. | Yeah, that makes sense. | none | ok (silent) |
| c11 | raw | Honestly, I have no idea where he is. | Honestly, I have no idea where he is. | none | ok (silent) |
| c12 | raw | Let me think about it and get back to you. | Let me think about it and get back to you. | none | ok (silent) |
| c13 | raw | The data is stored locally on the device. | The data is stored locally on the device. | none | ok (silent) |
| c14 | raw | Who did you talk to yesterday? | Who did you talk to yesterday? | none | ok (silent) |
| s01 | raw | So, um, I think we should, uh, start with the first part. | So, um, I think we should, uh, start with the first part. | none | ok (silent) |
| s02 | raw | I I went to the the office this morning. | I went to the office this morning. | none | ok (silent) |
| s03 | raw | Well, you know, it's kind of hard to explain. | Well, you know, it's kind of hard to explain. | none | ok (silent) |
| s04 | raw | We could, I mean, we could try it tomorrow. | We could, I mean, we could try it tomorrow. | none | ok (silent) |
| s05 | raw | Uh, yeah, I was, like, really tired after the flight. | Uh, yeah, I was, like, really tired after the flight. | none | ok (silent) |
| s06 | raw | It's, uh, it's not really what I expected. | It's, uh, it's not really what I expected. | none | ok (silent) |
| x01 | raw | Um, yesterday I go to, uh, to the market. | Um, yesterday I went to, uh, the market. | go -> went | exact fix |
| x02 | raw | He, uh, he don't know about it. | He, uh, he doesn't know about it. | do -> does | exact fix |
| x03 | raw | So I, I have went there, like, two times. | So I have been there, like, two times. | went -> been | exact fix |
| x04 | raw | We was, um, waiting for you. | We were, um, waiting for you. | was -> were | exact fix |
| x05 | raw | I'm, uh, agree with this plan. | I'm, uh, agree with this plan. | none | MISSED |
| o01 | raw | My English little-little. | My English is little-little. | +is | (open) |
| o02 | raw | Me and him was going to shop. | Me and him were going to shop. | was -> were | (open) |
| o03 | raw | This app very good for learn English. | This app is very good for learning English. | +is; learn -> learning | (open) |
| o04 | raw | Yesterday was raining whole day and we no go nowhere. | Yesterday it was raining the whole day and we didn't go anywhere. | +it; +the; no -> did not; nowhere -> anywhere | (open) |
| e01 | filtered | He go to work every day. | He goes to work every day. | go -> goes | exact fix |
| e02 | filtered | I have went there last year. | I went there last year. | -have | exact fix |
| e03 | filtered | She don't like coffee. | She doesn't like coffee. | do -> does | exact fix |
| e04 | filtered | I am agree with you. | I agree with you. | -am | exact fix |
| e05 | filtered | We was very tired after the trip. | We were very tired after the trip. | was -> were | exact fix |
| e06 | filtered | I bought new phone yesterday. | I bought a new phone yesterday. | +a | exact fix |
| e07 | filtered | It depends from the weather. | It depends on the weather. | from -> on | exact fix |
| e08 | filtered | I didn't went to the meeting. | I didn't go to the meeting. | went -> go | exact fix |
| e09 | filtered | There is many people in the room. | There were many people in the room. | is -> were | other edit |
| e10 | filtered | I live here since 2020. | I have lived here since 2020. | live -> have lived | exact fix |
| e11 | filtered | He said me that he was busy. | He said to me that he was busy. | +to | exact fix |
| e12 | filtered | I look forward to meet you. | I look forward to meeting you. | meet -> meeting | exact fix |
| e13 | filtered | She is married with a doctor. | She is married to a doctor. | with -> to | exact fix |
| e14 | filtered | How long you are working here? | How long are you working here? | +are; -are | exact fix |
| e15 | filtered | I have many informations about it. | I have a lot of information about it. | many informations -> a lot of information | exact fix |
| e16 | filtered | If I will see him, I will tell him. | If I see him, I will tell him. | -will | exact fix |
| e17 | filtered | He is engineer in big company. | He is an engineer in a big company. | +an; +a | exact fix |
| e18 | filtered | I am working here for five years. | I have been working here for five years. | am -> have been | exact fix |
| e19 | filtered | Yesterday I go to the gym and train legs. | Yesterday, I went to the gym and train my legs. | go -> went; +my | other edit |
| e20 | filtered | Can you explain me this rule? | Can you explain to me this rule? | +to | other edit |
| e21 | filtered | I am boring at this meeting. | I am bored at this meeting. | boring -> bored | exact fix |
| e22 | filtered | The people is waiting outside. | The people are waiting outside. | is -> are | exact fix |
| e23 | filtered | I want that you help me. | I want you to help me. | -that; +to | exact fix |
| e24 | filtered | She suggested me to take a taxi. | She suggested I take a taxi. | me to -> i | exact fix |
| e25 | filtered | Why you didn't tell me? | Why didn't you tell me? | -you; +you | exact fix |
| e26 | filtered | I very like this place. | I really like this place. | very -> really | exact fix |
| c01 | filtered | I went to the gym yesterday. | I went to the gym yesterday. | none | ok (silent) |
| c02 | filtered | She doesn't like coffee, but she drinks tea. | She doesn't like coffee, but she drinks tea. | none | ok (silent) |
| c03 | filtered | We've been working on this for two years. | We've been working on this for two years. | none | ok (silent) |
| c04 | filtered | Could you send me the file when you get a chance? | Could you send me the file when you get a chance? | none | ok (silent) |
| c05 | filtered | I'm not sure that's going to work. | I'm not sure that's going to work. | none | ok (silent) |
| c06 | filtered | If I see him, I'll tell him. | If I see him, I'll tell him. | none | ok (silent) |
| c07 | filtered | There are a lot of people outside. | There were a lot of people outside. | are -> were | FALSE ALARM |
| c08 | filtered | He told me he was busy. | He told me he was busy. | none | ok (silent) |
| c09 | filtered | I'm gonna grab a coffee, do you want one? | I'm gonna grab a coffee. Do you want one? | none | ok (silent) |
| c10 | filtered | That makes sense. | That makes sense. | none | ok (silent) |
| c11 | filtered | Honestly, I have no idea where he is. | Honestly, I have no idea where he is. | none | ok (silent) |
| c12 | filtered | Let me think about it and get back to you. | Let me think about it and get back to you. | none | ok (silent) |
| c13 | filtered | The data is stored locally on the device. | The data is stored locally on the device. | none | ok (silent) |
| c14 | filtered | Who did you talk to yesterday? | Who did you talk to yesterday? | none | ok (silent) |
| s01 | filtered | So I think we should start with the first part. | So I think we should start with the first part. | none | ok (silent) |
| s02 | filtered | I went to the office this morning. | I went to the office this morning. | none | ok (silent) |
| s03 | filtered | Well it's kind of hard to explain. | Well it's kind of hard to explain. | none | ok (silent) |
| s04 | filtered | We could try it tomorrow. | We could try it tomorrow. | none | ok (silent) |
| s05 | filtered | I was really tired after the flight. | I was really tired after the flight. | none | ok (silent) |
| s06 | filtered | It's not really what I expected. | It's not really what I expected. | none | ok (silent) |
| x01 | filtered | Yesterday I go to the market. | Yesterday I went to the market. | go -> went | exact fix |
| x02 | filtered | He don't know about it. | He doesn't know about it. | do -> does | exact fix |
| x03 | filtered | So I have went there two times. | So I have been there two times. | went -> been | exact fix |
| x04 | filtered | We was waiting for you. | We were waiting for you. | was -> were | exact fix |
| x05 | filtered | I'm agree with this plan. | I agree with this plan. | -am | exact fix |
| o01 | filtered | My English little-little. | My English is little-little. | +is | (open) |
| o02 | filtered | Me and him was going to shop. | Me and him were going to shop. | was -> were | (open) |
| o03 | filtered | This app very good for learn English. | This app is very good for learning English. | +is; learn -> learning | (open) |
| o04 | filtered | Yesterday was raining whole day and we no go nowhere. | Yesterday it was raining the whole day and we didn't go anywhere. | +it; +the; no -> did not; nowhere -> anywhere | (open) |
